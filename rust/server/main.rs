mod tables;
use axum::{
    Json, Router,
    extract::{DefaultBodyLimit, State},
    http::{HeaderMap, StatusCode as Code},
    routing::{get, post},
};
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    env, fs, io,
    path::Path,
    sync::{Arc, Mutex},
    time::{Duration, SystemTime, UNIX_EPOCH},
};
use tables::{Casino, Command};

/// Tentativas seguidas, uma por segundo, antes de reabrir o serviço. Com menos,
/// o systemd atingiria o limite de reinícios por minuto e desistiria.
const GIVE_UP: u32 = 15;

type Shared = Arc<Mutex<Service>>;
struct Service {
    casino: Casino,
    limits: BTreeMap<String, (u64, u64)>,
    admin: String,
    now: u64,
}
fn clock() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_millis() as u64
}
fn hash(token: &str) -> String {
    format!("{:x}", Sha256::digest(token.as_bytes()))
}
fn bearer(headers: HeaderMap) -> Result<String, Code> {
    headers
        .get("Authorization")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .filter(|v| v.len() == 64)
        .map(hash)
        .ok_or(Code::UNAUTHORIZED)
}

// Credenciais de instalações têm outro namespace. Não autorizam métricas
// nem dão acesso aos dispositivos provisionados manualmente.
fn identity(headers: HeaderMap) -> Result<(String, Option<String>), Code> {
    if let Some(token) = headers
        .get("Authorization")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Installation "))
    {
        if token.len() != 64 || !token.bytes().all(|b| b.is_ascii_hexdigit()) {
            return Err(Code::UNAUTHORIZED);
        }
        return Ok((
            format!("i-{}", hash(token)),
            Some(playtable_casino::economy::installation_key(token)),
        ));
    }
    Ok((bearer(headers)?, None))
}
impl Service {
    fn advance(&mut self) -> Result<u64, Code> {
        self.now = self.now.max(clock());
        self.casino
            .tick(self.now)
            .map_err(|_| Code::SERVICE_UNAVAILABLE)?;
        Ok(self.now)
    }
    fn handle(
        &mut self,
        user: String,
        key: Option<String>,
        mut cmd: Command,
    ) -> Result<Json<Value>, Code> {
        let second = clock() / 1000;
        if key.is_none() && !self.casino.provisioned(&user) {
            return Err(Code::UNAUTHORIZED);
        }
        if self.limits.len() >= 4096 {
            self.limits.retain(|_, (at, _)| *at == second);
            if self.limits.len() >= 4096 {
                return Err(Code::TOO_MANY_REQUESTS);
            }
        }
        let limit = self.limits.entry(user.clone()).or_default();
        if limit.0 != second {
            *limit = (second, 0);
        }
        limit.1 += 1;
        if limit.1 > 24 {
            self.casino.reject();
            return Err(Code::TOO_MANY_REQUESTS);
        }
        self.now = self.now.max(clock());
        if let Some(key) = key {
            if let Some(progress) = self.casino.connect(&user, key, &mut cmd, self.now)? {
                return Ok(Json(progress));
            }
        } else if cmd.batch.is_some() || cmd.action == "install" {
            return Err(Code::FORBIDDEN);
        }
        self.casino
            .request(&user, cmd, self.now)
            .map(Json)
            .map_err(|reason| {
                self.casino.reject();
                let code = match reason {
                    "storage" | "random" | "settlement" | "missing_profile" => {
                        Code::SERVICE_UNAVAILABLE
                    }
                    "locked" | "notice" | "proof" => Code::FORBIDDEN,
                    _ => Code::CONFLICT,
                };
                eprintln!(r#"{{"event":"command_rejected","reason":"{reason}"}}"#);
                code
            })
    }
}
async fn sync(
    State(service): State<Shared>,
    headers: HeaderMap,
    Json(cmd): Json<Command>,
) -> Result<Json<Value>, Code> {
    let (user, key) = identity(headers)?;
    tokio::task::spawn_blocking(move || {
        service
            .lock()
            .map_err(|_| Code::SERVICE_UNAVAILABLE)?
            .handle(user, key, cmd)
    })
    .await
    .map_err(|_| Code::SERVICE_UNAVAILABLE)?
}
async fn metrics(
    State(service): State<Shared>,
    headers: HeaderMap,
) -> Result<([(&'static str, &'static str); 1], Json<Value>), Code> {
    let user = bearer(headers)?;
    tokio::task::spawn_blocking(move || {
        let mut svc = service.lock().map_err(|_| Code::SERVICE_UNAVAILABLE)?;
        if user != svc.admin {
            return Err(Code::FORBIDDEN);
        }
        let now = svc.advance()?;
        Ok((
            [("cache-control", "no-store")],
            Json(svc.casino.metrics(now)),
        ))
    })
    .await
    .map_err(|_| Code::SERVICE_UNAVAILABLE)?
}
fn secret() -> io::Result<String> {
    let mut b = [0u8; 32];
    getrandom::fill(&mut b).map_err(|_| io::ErrorKind::Other)?;
    Ok(format!("{:x}", Sha256::digest(b)))
}
fn router(shared: Shared) -> Router {
    Router::new()
        .route("/api/v1/casino/sync", post(sync))
        .route("/api/v1/casino/metrics", get(metrics))
        .layer(DefaultBodyLimit::max(32768))
        .with_state(shared)
}
#[tokio::main]
async fn main() -> io::Result<()> {
    if env::args().nth(1).as_deref() == Some("device") {
        let token = secret()?;
        let key = secret()?;
        println!(
            "{}",
            serde_json::json!({"token":token,"id":hash(&token),"device_key":key})
        );
        return Ok(());
    }
    let dir = env::var("PLAYTABLE_STATE").expect("PLAYTABLE_STATE");
    let admin = env::var("PLAYTABLE_METRICS_TOKEN").expect("PLAYTABLE_METRICS_TOKEN");
    let devices = Path::new(&dir).join("devices.json");
    let keys: BTreeMap<String, String> = if devices.try_exists()? {
        serde_json::from_slice(&fs::read(devices)?)?
    } else {
        BTreeMap::new()
    };
    let valid = |v: &str| v.len() == 64 && v.bytes().all(|b| b.is_ascii_hexdigit());
    if !valid(&admin)
        || keys.contains_key(&hash(&admin))
        || keys
            .iter()
            .any(|(id, key)| !valid(id) || !valid(key) || key == &admin)
        || keys
            .values()
            .collect::<std::collections::BTreeSet<_>>()
            .len()
            != keys.len()
    {
        return Err(io::ErrorKind::InvalidInput.into());
    }
    let service = Arc::new(Mutex::new(Service {
        limits: BTreeMap::new(),
        casino: Casino::open(Path::new(&dir), keys)?,
        admin: hash(&admin),
        now: clock(),
    }));
    let port = env::var("PLAYTABLE_PORT")
        .unwrap_or("8076".to_owned())
        .parse::<u16>()
        .map_err(|_| io::ErrorKind::InvalidInput)?;
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", port)).await?;
    let ticker = service.clone();
    std::thread::spawn(move || {
        let mut failures = 0;
        loop {
            // Uma gravação que falhou só se resolve relendo os diários. Encerrar
            // deixa o systemd reabrir o serviço, que retoma do que foi gravado.
            match ticker.lock().map(|mut service| service.advance().is_ok()) {
                Ok(true) => failures = 0,
                Ok(false) => {
                    failures += 1;
                    eprintln!(r#"{{"event":"settlement_unavailable"}}"#);
                    if failures >= GIVE_UP {
                        std::process::exit(1);
                    }
                    std::thread::sleep(Duration::from_secs(1));
                }
                Err(_) => std::process::exit(1),
            }
            std::thread::sleep(Duration::from_millis(50));
        }
    });
    axum::serve(listener, router(service)).await
}
