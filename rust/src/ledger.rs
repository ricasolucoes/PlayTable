//! Um registro por confirmação. A cabeça assinada é o ponto de commit.
//! Um processo interrompido antes do rename deixa apenas uma cauda ignorada.
use hmac::{Hmac, Mac};
use sha2::Sha256;
use std::fs::{self, File, OpenOptions};
use std::io::{self, BufRead, BufReader, Read, Seek, SeekFrom, Write};
use std::path::{Path, PathBuf};

type Tag = [u8; 32];
const MAX_LINE: usize = 64 * 1024;

pub struct Journal {
    path: PathBuf,
    file: File,
    key: Tag,
    tip: Tag,
    size: u64,
}

fn mac(key: &Tag, previous: &Tag, data: &[u8]) -> Hmac<Sha256> {
    let mut auth = Hmac::new_from_slice(key).expect("HMAC accepts 32 bytes");
    auth.update(previous);
    auth.update(data);
    auth
}

fn private_file(path: &Path) -> io::Result<File> {
    let mut options = OpenOptions::new();
    options.create(true).read(true).write(true).truncate(false);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    options.open(path)
}

fn read_tag(path: &Path) -> io::Result<Tag> {
    let mut file = File::open(path)?;
    let mut tag = [0; 32];
    if file.metadata()?.len() != tag.len() as u64 {
        return Err(io::ErrorKind::InvalidData.into());
    }
    file.read_exact(&mut tag)?;
    Ok(tag)
}

fn replace(dir: &Path, name: &str, bytes: &[u8]) -> io::Result<()> {
    let tmp = dir.join("pending");
    let mut file = private_file(&tmp)?;
    file.set_len(0)?;
    file.write_all(bytes)?;
    file.sync_all()?;
    drop(file);
    fs::rename(tmp, dir.join(name))?;
    #[cfg(unix)]
    File::open(dir)?.sync_all()?;
    Ok(())
}

impl Journal {
    // A credencial nunca revela a chave do diário ou o pseudônimo dos recibos.
    pub(crate) fn installation_token(&self) -> String {
        format!(
            "{:x}",
            mac(&self.key, &[0; 32], b"PlayTable:installation:v1")
                .finalize()
                .into_bytes()
        )
    }

    pub(crate) fn cache(&self, data: &[u8]) -> io::Result<()> {
        let tag = mac(&self.key, &[0; 32], b"PlayTable:cache:v1")
            .finalize()
            .into_bytes();
        let signature = mac(&self.key, &tag.into(), data).finalize().into_bytes();
        replace(&self.path, "online", &[&signature[..], data].concat())
    }

    pub(crate) fn cached(&self) -> io::Result<Option<Vec<u8>>> {
        let path = self.path.join("online");
        if !path.try_exists()? {
            return Ok(None);
        }
        let bytes = fs::read(path)?;
        let (signature, data) = bytes
            .split_at_checked(32)
            .ok_or(io::ErrorKind::InvalidData)?;
        let tag = mac(&self.key, &[0; 32], b"PlayTable:cache:v1")
            .finalize()
            .into_bytes();
        mac(&self.key, &tag.into(), data)
            .verify_slice(signature)
            .map_err(|_| io::ErrorKind::InvalidData)?;
        Ok(Some(data.to_vec()))
    }

    // Pseudônimo estável do diário, independente do caminho e da credencial HTTP.
    pub fn profile_id(&self) -> String {
        format!(
            "{:x}",
            mac(&self.key, &[0; 32], b"PlayTable:profile:v1")
                .finalize()
                .into_bytes()
        )
    }

    pub fn open(path: &Path, mut replay: impl FnMut(&[u8]) -> io::Result<()>) -> io::Result<Self> {
        fs::create_dir_all(path)?;
        let mut file = private_file(&path.join("events"))?;
        file.try_lock()?;
        let key_path = path.join("local.key");
        let head = path.join("head");
        let length = file.metadata()?.len();
        if !key_path.try_exists()? && !head.try_exists()? && length == 0 {
            let mut key = [0; 32];
            getrandom::fill(&mut key).map_err(|_| io::ErrorKind::Other)?;
            replace(path, "local.key", &key)?;
        }
        let key = read_tag(&key_path)?;
        let mut tip: Tag = mac(&key, &[0; 32], b"PlayTable wallet v1")
            .finalize()
            .into_bytes()
            .into();
        if !head.try_exists()? && length == 0 {
            replace(path, "head", &tip)?;
        }
        let expected = read_tag(&head)?;
        let mut size = 0;
        let mut reader = BufReader::new(&mut file);
        let mut line = Vec::new();
        while tip != expected {
            line.clear();
            let n = reader
                .by_ref()
                .take(MAX_LINE as u64)
                .read_until(b'\n', &mut line)?;
            if n == 0 || line.last() != Some(&b'\n') {
                return Err(io::ErrorKind::InvalidData.into());
            }
            tip = mac(&key, &tip, &line).finalize().into_bytes().into();
            replay(&line)?;
            size += n as u64;
        }
        Ok(Self {
            path: path.to_owned(),
            file,
            key,
            tip,
            size,
        })
    }

    pub fn append(&mut self, mut line: Vec<u8>) -> io::Result<()> {
        line.push(b'\n');
        if line.len() >= MAX_LINE || read_tag(&self.path.join("head"))? != self.tip {
            return Err(io::ErrorKind::InvalidData.into());
        }
        let tip: Tag = mac(&self.key, &self.tip, &line)
            .finalize()
            .into_bytes()
            .into();
        self.file.set_len(self.size)?;
        self.file.seek(SeekFrom::Start(self.size))?;
        self.file.write_all(&line)?;
        self.file.sync_all()?;
        replace(&self.path, "head", &tip)?;
        self.tip = tip;
        self.size += line.len() as u64;
        Ok(())
    }
}
