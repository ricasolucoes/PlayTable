//! O diretório das salas. Cada sala tem a sua trava: encaminhar uma jogada
//! nunca disputa o diretório nem espera por outra mesa.
//!
//! Ordem das travas: diretório e depois sala, e nunca as duas ao mesmo tempo
//! no caminho de uma jogada.
use crate::{
    room::{Pass, Room, Tx},
    wire::{Hello, MAX_SEATS, OLDEST_PROTOCOL, PROTOCOL, Refusal, clean_name, valid_game},
};
use bytes::Bytes;
use rand::seq::IndexedRandom;
use serde_json::{Value, json};
use std::{
    collections::{HashMap, VecDeque},
    sync::{
        Arc, Mutex, MutexGuard, PoisonError,
        atomic::{AtomicU64, Ordering::Relaxed},
    },
    time::{Duration, Instant},
};

/// Sem O/0 nem I/1, que se confundem quando o código é ditado.
const ALPHABET: &[u8] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CODE_LEN: usize = 5;
const LIST_LIMIT: usize = 200;
const LIST_AGE: Duration = Duration::from_secs(1);

type Shared = Arc<Mutex<Room>>;

#[derive(Default)]
struct Directory {
    rooms: HashMap<String, Shared>,
    /// Salas públicas por jogo, na ordem em que abriram. Quem já começou ou
    /// fechou sai daqui na próxima procura.
    open: HashMap<String, VecDeque<String>>,
}

pub struct Hub {
    directory: Mutex<Directory>,
    lists: Mutex<HashMap<(u32, String), (Instant, Bytes)>>,
    max_rooms: usize,
    links: AtomicU64,
    pub moves: AtomicU64,
    pub created: AtomicU64,
}

/// Uma conexão sentada numa sala.
pub struct Session {
    room: Shared,
    pass: Pass,
}

/// Uma mesa que entrou em pânico não pode levar as outras junto.
fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Hub {
    pub fn new(max_rooms: usize) -> Self {
        Self {
            directory: Mutex::default(),
            lists: Mutex::default(),
            max_rooms,
            links: AtomicU64::new(1),
            moves: AtomicU64::new(0),
            created: AtomicU64::new(0),
        }
    }

    pub fn enter(&self, hello: Hello, tx: Tx, now: Instant) -> Result<Session, Refusal> {
        let version = hello.version();
        if !(OLDEST_PROTOCOL..=PROTOCOL).contains(&version) {
            return Err(Refusal::Version);
        }
        let link = self.links.fetch_add(1, Relaxed);
        match hello {
            Hello::Create {
                game,
                name,
                seats,
                min,
                public,
                ..
            } => {
                check(&game, seats, min)?;
                self.create(link, clean_name(&name), tx, now, |code| {
                    let mut room = Room::new(code, game, seats, min, now);
                    room.version = version;
                    room.public = public;
                    room
                })
            }
            Hello::Quick {
                game,
                name,
                seats,
                min,
                ..
            } => {
                check(&game, seats, min)?;
                let name = clean_name(&name);
                if let Some(session) =
                    self.seat_in_open(&game, version, seats, &name, link, &tx, now)
                {
                    return Ok(session);
                }
                self.create(link, name, tx, now, |code| {
                    let mut room = Room::new(code, game, seats, min, now).quick();
                    room.version = version;
                    room
                })
            }
            Hello::Join { code, name, .. } => {
                let room = self.find(&code, version)?;
                let pass = lock(&room).join(clean_name(&name), link, tx, now)?;
                Ok(Session { room, pass })
            }
            Hello::Resume {
                code, token, seen, ..
            } => {
                let room = self.find(&code, version)?;
                let pass = lock(&room).resume(&token, seen, link, tx, now)?;
                Ok(Session { room, pass })
            }
        }
    }

    fn find(&self, code: &str, version: u32) -> Result<Shared, Refusal> {
        let code = code.trim().to_ascii_uppercase();
        let room = lock(&self.directory).rooms.get(&code).cloned();
        let room = room.ok_or(Refusal::NotFound)?;
        if lock(&room).version != version {
            return Err(Refusal::Version);
        }
        Ok(room)
    }

    fn create(
        &self,
        link: u64,
        name: String,
        tx: Tx,
        now: Instant,
        build: impl FnOnce(String) -> Room,
    ) -> Result<Session, Refusal> {
        let mut rng = rand::rng();
        let mut directory = lock(&self.directory);
        if directory.rooms.len() >= self.max_rooms {
            return Err(Refusal::Busy);
        }
        let code = loop {
            let code: String = (0..CODE_LEN)
                .map(|_| *ALPHABET.choose(&mut rng).expect("alfabeto") as char)
                .collect();
            if !directory.rooms.contains_key(&code) {
                break code;
            }
        };
        let mut room = build(code.clone());
        let pass = room.join(name, link, tx, now)?;
        if room.public {
            directory
                .open
                .entry(room.game.clone())
                .or_default()
                .push_back(code.clone());
        }
        let room = Arc::new(Mutex::new(room));
        directory.rooms.insert(code, room.clone());
        self.created.fetch_add(1, Relaxed);
        Ok(Session { room, pass })
    }

    /// Partida rápida: a sala pública mais antiga do jogo com o mesmo tamanho.
    #[allow(clippy::too_many_arguments)]
    fn seat_in_open(
        &self,
        game: &str,
        version: u32,
        seats: usize,
        name: &str,
        link: u64,
        tx: &Tx,
        now: Instant,
    ) -> Option<Session> {
        let mut directory = lock(&self.directory);
        let Directory { rooms, open } = &mut *directory;
        let queue = open.get_mut(game)?;
        let mut found = None;
        queue.retain(|code| {
            let Some(room) = rooms.get(code) else {
                return false;
            };
            if found.is_some() {
                return true;
            }
            let mut table = lock(room);
            // Uma sala só com gente desconectada não é companhia para ninguém.
            if table.joinable()
                && table.version == version
                && table.cap() == seats
                && table.online() > 0
                && let Ok(pass) = table.join(name.to_owned(), link, tx.clone(), now)
            {
                found = Some(Session {
                    room: room.clone(),
                    pass,
                });
            }
            table.waiting()
        });
        if queue.is_empty() {
            open.remove(game);
        }
        found
    }

    /// Salas públicas com vaga, as mais novas primeiro. Sem jogo, vêm as de
    /// todos. A resposta pronta vale por um segundo, então
    /// mil telas atualizando custam uma varredura.
    pub fn list(&self, game: &str, version: u32, now: Instant) -> Bytes {
        if !(game.is_empty() || valid_game(game)) {
            return Bytes::from_static(br#"{"rooms":[]}"#);
        }
        if !(OLDEST_PROTOCOL..=PROTOCOL).contains(&version) {
            return Bytes::from_static(br#"{"rooms":[]}"#);
        }
        let key = (version, game.to_owned());
        if let Some((at, body)) = lock(&self.lists).get(&key)
            && now.saturating_duration_since(*at) < LIST_AGE
        {
            return body.clone();
        }
        let rooms: Vec<Shared> = {
            let directory = lock(&self.directory);
            let open = directory.open.iter();
            open.filter(|(id, _)| game.is_empty() || *id == game)
                .flat_map(|(_, codes)| codes)
                .filter_map(|c| directory.rooms.get(c).cloned())
                .collect()
        };
        let mut list: Vec<(Instant, Value)> = rooms
            .iter()
            .filter_map(|r| {
                let room = lock(r);
                (room.version == version && room.joinable() && room.online() > 0)
                    .then(|| (room.opened, room.summary()))
            })
            .collect();
        list.sort_by_key(|(opened, _)| std::cmp::Reverse(*opened));
        list.truncate(LIST_LIMIT);
        let list: Vec<Value> = list.into_iter().map(|(_, room)| room).collect();
        let body = Bytes::from(json!({ "rooms": list }).to_string());
        let mut lists = lock(&self.lists);
        if lists.len() >= 256 {
            lists.retain(|_, (at, _)| now.saturating_duration_since(*at) < LIST_AGE);
        }
        lists.insert(key, (now, body.clone()));
        body
    }

    /// Prazos de todas as salas. O diretório só fica travado para copiar a
    /// lista e para apagar as que acabaram.
    pub fn sweep(&self, now: Instant) {
        let rooms: Vec<Shared> = lock(&self.directory).rooms.values().cloned().collect();
        let ended: Vec<String> = rooms
            .iter()
            .filter_map(|r| {
                let mut room = lock(r);
                (!room.tick(now)).then(|| room.code.clone())
            })
            .collect();
        if ended.is_empty() {
            return;
        }
        let mut directory = lock(&self.directory);
        for code in &ended {
            directory.rooms.remove(code);
        }
        let Directory { rooms, open } = &mut *directory;
        open.retain(|_, queue| {
            queue.retain(|code| rooms.contains_key(code));
            !queue.is_empty()
        });
    }

    pub fn status(&self) -> Value {
        let rooms: Vec<Shared> = lock(&self.directory).rooms.values().cloned().collect();
        let (mut playing, mut players) = (0, 0);
        for room in &rooms {
            let room = lock(room);
            playing += usize::from(!room.waiting() && !room.closed());
            players += room.online();
        }
        json!({
            "status": "ok", "protocol": PROTOCOL, "rooms": rooms.len(), "playing": playing,
            "players": players, "moves": self.moves.load(Relaxed),
            "created": self.created.load(Relaxed),
        })
    }
}

fn check(game: &str, seats: usize, min: usize) -> Result<(), Refusal> {
    let fits = (2..=MAX_SEATS).contains(&seats) && (2..=seats).contains(&min);
    if valid_game(game) && fits {
        Ok(())
    } else {
        Err(Refusal::BadRequest)
    }
}

impl Session {
    pub fn start(&self, now: Instant) {
        lock(&self.room).start(self.pass, now);
    }

    pub fn forward(&self, frame: Bytes, now: Instant) -> Result<(), Refusal> {
        lock(&self.room).forward(self.pass, frame, now)
    }

    pub fn leave(&self, now: Instant) {
        lock(&self.room).leave(self.pass, now);
    }

    pub fn lost(&self, now: Instant) {
        lock(&self.room).lost(self.pass, now);
    }
}
