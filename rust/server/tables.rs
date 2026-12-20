//! Sequenciador único. Registra o sorteio ANTES de liquidar cada carteira.
//! Se cair entre duas carteiras, reexecuta a mesma chave até registrar Done.
use axum::http::StatusCode as Code;
use playtable_casino::{
    economy::{Bets, DRAGON_TIGER, DragonCards, NOTICE, Play, Proof, Wallet, random_pocket},
    ledger::Journal,
    roulette,
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet, VecDeque},
    fs, io,
    path::{Path, PathBuf},
};

#[cfg(test)]
#[path = "tests.rs"]
mod tests;

#[path = "bluff.rs"]
mod bluff;

pub const LAUNCH: u64 = 10_000;
pub const FLIGHT: u64 = 10_000;
pub const CUTOFF: u64 = LAUNCH + FLIGHT * 7 / 10;
pub const CYCLE: u64 = LAUNCH + FLIGHT + 4_000;
const TTL: u64 = 12_000;
const CAPACITY: usize = 6;
type Id = String;
type Result<T> = std::result::Result<T, &'static str>;

// Tanto os comandos antigos quanto o diário anterior à segunda modalidade
// identificavam implicitamente a roleta.
#[derive(Clone, Copy, Default, Deserialize, PartialEq, Serialize)]
pub enum TableGame {
    #[default]
    #[serde(rename = "roleta_americana")]
    Roulette,
    #[serde(rename = "dragon_tiger")]
    DragonTiger,
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Command {
    pub bluff: Option<bluff::Request>,
    pub batch: Option<playtable_casino::economy::Batch>,
    pub play: Option<Play>,
    pub action: String,
    pub game: TableGame,
    pub table: u64,
    pub round: u64,
    pub edit: u64,
    pub bets: Bets,
    pub proof: Option<Proof>,
    pub notice: u32,
    pub page: usize,
    pub revision: Option<u64>,
}

#[derive(Serialize, Deserialize)]
enum Event {
    Join {
        user: Id,
        table: u64,
        at: u64,
        #[serde(default)]
        game: TableGame,
    },
    Leave {
        user: Id,
        at: u64,
        expired: bool,
    },
    Select {
        user: Id,
        bets: Bets,
    },
    Draw {
        table: u64,
        pocket: String,
    },
    Deal {
        table: u64,
        cards: DragonCards,
    },
    Done {
        table: u64,
    },
    Start {
        table: u64,
        at: u64,
    },
}
enum Outcome {
    Pocket(String),
    Cards(DragonCards),
}
#[derive(Default)]
struct Seat {
    table: u64,
    entered: u64,
    seen: u64,
    edit: u64,
    bets: Bets,
}
#[derive(Default)]
struct Table {
    game: TableGame,
    start: u64,
    outcome: Option<Outcome>,
    done: bool,
    recent: VecDeque<String>,
}
#[derive(Default, Serialize)]
struct Usage {
    visits: u64,
    exits: u64,
    timeouts: u64,
    seconds: u64,
    peak: usize,
    edits: u64,
    clears: u64,
    rounds: u64,
    empty_rounds: u64,
    outcomes: BTreeMap<String, u64>,
    colors: BTreeMap<String, u64>,
    dragon_tiger: BTreeMap<String, u64>,
    daily: BTreeMap<u64, [u64; 3]>,
    hourly: BTreeMap<u64, u64>,
    by_table: BTreeMap<u64, [u64; 3]>,
    #[serde(skip)]
    visitors: BTreeSet<String>,
}
#[derive(Default)]
struct Floor {
    tables: BTreeMap<u64, Table>,
    seats: BTreeMap<Id, Seat>,
    next: u64,
    usage: Usage,
}
impl Floor {
    fn occupied(&self, id: u64) -> usize {
        self.seats.values().filter(|s| s.table == id).count()
    }
    fn apply(&mut self, event: Event) {
        let stats = &mut self.usage;
        match event {
            Event::Join {
                user,
                table,
                at,
                game,
            } => {
                self.next = self.next.max(table);
                self.tables.entry(table).or_insert_with(|| Table {
                    game,
                    start: at,
                    ..Default::default()
                });
                stats.visitors.insert(user.clone());
                self.seats.insert(
                    user,
                    Seat {
                        table,
                        seen: at,
                        entered: at,
                        ..Default::default()
                    },
                );
                stats.visits += 1;
                stats.peak = stats.peak.max(self.seats.len());
                stats.daily.entry(at / 86_400_000).or_default()[0] += 1;
                *stats.hourly.entry(at / 3_600_000 % 24).or_default() += 1;
                stats.by_table.entry(table).or_default()[0] += 1;
            }
            Event::Leave { user, at, expired } => {
                if let Some(s) = self.seats.remove(&user) {
                    stats.seconds += at.saturating_sub(s.entered) / 1000;
                    stats.exits += 1;
                    stats.timeouts += u64::from(expired);
                    if self.occupied(s.table) == 0 {
                        self.tables.remove(&s.table);
                    }
                }
            }
            Event::Select { user, bets } => {
                let s = self.seats.get_mut(&user).unwrap();
                s.edit += 1;
                stats.edits += 1;
                stats.clears += u64::from(bets.is_empty());
                s.bets = bets;
            }
            Event::Draw { table, pocket } => {
                self.tables.get_mut(&table).unwrap().outcome = Some(Outcome::Pocket(pocket))
            }
            Event::Deal { table, cards } => {
                self.tables.get_mut(&table).unwrap().outcome = Some(Outcome::Cards(cards))
            }
            Event::Done { table } => {
                let t = self.tables.get_mut(&table).unwrap();
                t.done = true;
                let result = match t.outcome.as_ref().unwrap() {
                    Outcome::Pocket(n) => {
                        *stats.colors.entry(roulette::color(n).into()).or_default() += 1;
                        *stats.outcomes.entry(n.clone()).or_default() += 1;
                        n.clone()
                    }
                    Outcome::Cards(cards) => {
                        let winner = cards.winner().to_owned();
                        *stats.dragon_tiger.entry(winner.clone()).or_default() += 1;
                        winner
                    }
                };
                t.recent.push_front(result);
                t.recent.truncate(20);
                let count = self
                    .seats
                    .values()
                    .filter(|s| s.table == table && !s.bets.is_empty())
                    .count() as u64;
                stats.rounds += 1;
                stats.empty_rounds += u64::from(count == 0);
                let day = stats
                    .daily
                    .entry((t.start + CUTOFF) / 86_400_000)
                    .or_default();
                day[1] += 1;
                day[2] += count;
                let row = stats.by_table.entry(table).or_default();
                row[1] += 1;
                row[2] += count;
            }
            Event::Start { table, at } => {
                let t = self.tables.get_mut(&table).unwrap();
                t.outcome = None;
                t.done = false;
                t.start = at;
                for s in self.seats.values_mut().filter(|s| s.table == table) {
                    s.bets.clear();
                    s.edit = 0;
                }
            }
        }
    }
    // A próxima mesa fica disponível ao atingir quatro. As vagas cinco e seis
    // continuam selecionáveis na lista, sem mover ninguém automaticamente.
    fn available(&self, game: TableGame) -> Vec<(u64, usize)> {
        let mut rows: Vec<_> = self
            .tables
            .iter()
            .filter(|(_, t)| t.game == game)
            .map(|(&id, _)| (id, self.occupied(id)))
            .collect();
        if rows.iter().all(|(_, n)| *n > CAPACITY / 2) {
            rows.push((self.next + 1, 0));
        }
        rows
    }
}

pub struct Casino {
    bluff: bluff::Lobby,
    profiles: PathBuf,
    active: BTreeMap<Id, u64>,
    importing: BTreeMap<Id, (u64, Wallet)>,
    floor: Floor,
    log: Journal,
    wallets: BTreeMap<Id, Wallet>,
    keys: BTreeMap<Id, String>,
    failed: bool,
    rejected: u64,
    recovering: bool,
}
impl Casino {
    pub fn open(dir: &Path, keys: BTreeMap<Id, String>) -> io::Result<Self> {
        let mut floor = Floor::default();
        let log = Journal::open(&dir.join("tables"), |line| {
            floor.apply(serde_json::from_slice(line)?);
            Ok(())
        })?;
        let mut wallets = BTreeMap::new();
        let profiles = dir.join("profiles");
        fs::create_dir_all(&profiles)?;
        let mut active = BTreeMap::new();
        // Após reiniciar, uma seleção pendente deve poder ser liquidada
        // mesmo que o aparelho ainda não tenha voltado à rede.
        for user in floor.seats.keys().filter(|id| id.starts_with("i-")) {
            let path = profiles.join(user);
            if !path.join("head").try_exists()? {
                return Err(io::ErrorKind::NotFound.into());
            }
            wallets.insert(user.clone(), Wallet::open(&path)?);
            active.insert(user.clone(), 0);
        }
        for user in keys.keys() {
            wallets.insert(
                user.clone(),
                Wallet::open(&dir.join("profiles").join(user))?,
            );
        }
        Ok(Self {
            bluff: bluff::Lobby::default(),
            profiles,
            active,
            importing: BTreeMap::new(),
            floor,
            log,
            wallets,
            keys,
            failed: false,
            rejected: 0,
            recovering: true,
        })
    }
    pub fn provisioned(&self, user: &str) -> bool {
        !user.starts_with("i-") && self.keys.contains_key(user)
    }

    pub fn connect(
        &mut self,
        user: &str,
        key: String,
        cmd: &mut Command,
        now: u64,
    ) -> std::result::Result<Option<Value>, Code> {
        let install = cmd.action == "install";
        if install != cmd.batch.is_some()
            || (install && (cmd.proof.is_some() || cmd.play.is_some() || cmd.notice != 0))
        {
            return Err(Code::BAD_REQUEST);
        }
        if !self.wallets.contains_key(user) {
            let path = self.profiles.join(user);
            if !path.try_exists().map_err(|_| Code::SERVICE_UNAVAILABLE)? {
                let batch = cmd.batch.take().ok_or(Code::UNAUTHORIZED)?;
                let staging = self.profiles.join(format!("pending-{user}"));
                // Evita reler o diário inteiro a cada página de um histórico longo.
                // O diretório temporário também permite retomar após uma queda.
                let mut wallet = match self.importing.remove(user) {
                    Some((_, wallet)) => wallet,
                    None => Wallet::open(&staging).map_err(|_| Code::SERVICE_UNAVAILABLE)?,
                };
                // A resposta pode ter se perdido. Retomar do primeiro evento
                // ainda não confirmado, sem creditar os anteriores de novo.
                if batch.start != wallet.status().revision
                    || !wallet.replay_batch(batch).map_err(|_| Code::CONFLICT)?
                {
                    let resume = wallet.status().revision;
                    if self.importing.len() < 32 {
                        self.importing.insert(user.into(), (now, wallet));
                    }
                    return Ok(Some(json!({"resume": resume})));
                }
                drop(wallet);
                fs::rename(&staging, &path)
                    .and_then(|_| fs::File::open(&self.profiles)?.sync_all())
                    .map_err(|_| Code::SERVICE_UNAVAILABLE)?;
            }
            if !path.join("head").is_file() {
                return Err(Code::SERVICE_UNAVAILABLE);
            }
            let wallet = Wallet::open(&path).map_err(|_| Code::SERVICE_UNAVAILABLE)?;
            self.wallets.insert(user.into(), wallet);
        }
        self.active.insert(user.into(), now);
        self.keys.insert(user.into(), key);
        if install {
            cmd.action = "state".into();
            cmd.batch = None;
        }
        Ok(None)
    }
    fn save(&mut self, e: Event) -> Result<()> {
        if self.failed
            || self
                .log
                .append(serde_json::to_vec(&e).map_err(|_| "invalid")?)
                .is_err()
        {
            self.failed = true;
            return Err("storage");
        }
        self.floor.apply(e);
        Ok(())
    }
    pub fn tick(&mut self, now: u64) -> Result<()> {
        self.bluff.tick(now);
        if self.recovering {
            // Não gravamos todos os heartbeats em disco. Permite retomar o
            // mesmo lugar durante uma janela de reconexão após reiniciar.
            for seat in self.floor.seats.values_mut() {
                seat.seen = now;
            }
            self.recovering = false;
        }
        if self.failed {
            return Err("storage");
        }
        for id in self.floor.tables.keys().copied().collect::<Vec<_>>() {
            let start = self.floor.tables[&id].start;
            let ms = now.saturating_sub(start);
            if ms >= CUTOFF && !self.floor.tables[&id].done {
                if self.floor.tables[&id].outcome.is_none() {
                    let draw = match self.floor.tables[&id].game {
                        TableGame::Roulette => Event::Draw {
                            table: id,
                            pocket: random_pocket().map_err(|_| "random")?.into(),
                        },
                        TableGame::DragonTiger => Event::Deal {
                            table: id,
                            cards: DragonCards::draw().map_err(|_| "random")?,
                        },
                    };
                    self.save(draw)?;
                }
                let outcome = self.floor.tables[&id].outcome.as_ref().unwrap();
                for (user, s) in &self.floor.seats {
                    if s.table == id && !s.bets.is_empty() {
                        let wallet = self.wallets.get_mut(user).ok_or("missing_profile")?;
                        let key = format!("{id}:{start}");
                        match outcome {
                            Outcome::Pocket(n) => wallet.close_table(s.bets.clone(), key, n),
                            Outcome::Cards(c) => wallet.close_dragon_table(s.bets.clone(), key, *c),
                        }
                        .map_err(|_| "settlement")?;
                    }
                }
                self.save(Event::Done { table: id })?;
            }
            if ms >= CYCLE {
                self.save(Event::Start {
                    table: id,
                    at: start + (ms / CYCLE) * CYCLE,
                })?;
            }
        }
        let stale: Vec<_> = self
            .floor
            .seats
            .iter()
            .filter(|(_, s)| {
                now.saturating_sub(s.seen) >= TTL
                    && (s.bets.is_empty() || self.floor.tables[&s.table].done)
            })
            .map(|(user, s)| (user.clone(), s.seen + TTL))
            .collect();
        for (user, at) in stale {
            self.save(Event::Leave {
                user,
                at,
                expired: true,
            })?;
        }
        self.active.retain(|user, seen| {
            if now.saturating_sub(*seen) < 120_000 || self.floor.seats.contains_key(user) {
                return true;
            }
            self.keys.remove(user);
            self.wallets.remove(user);
            false
        });
        self.importing
            .retain(|_, (seen, _)| now.saturating_sub(*seen) < 30_000);
        Ok(())
    }
    fn join(&mut self, user: &str, game: TableGame, table: u64, now: u64) -> Result<()> {
        let current = self.floor.seats.get(user);
        if let Some(s) = current {
            if self.floor.tables[&s.table].game == game && (table == 0 || s.table == table) {
                return Ok(());
            }
            if !s.bets.is_empty() && !self.floor.tables[&s.table].done {
                return Err("pending");
            }
        }
        let choices = self.floor.available(game);
        let target = choices
            .into_iter()
            .find(|&(id, n)| {
                if table == 0 {
                    n <= CAPACITY / 2
                } else {
                    id == table && n < CAPACITY
                }
            })
            .ok_or("full")?
            .0;
        if current.is_some() {
            self.save(Event::Leave {
                user: user.into(),
                at: now,
                expired: false,
            })?;
        }
        self.save(Event::Join {
            game,
            user: user.into(),
            table: target,
            at: now,
        })
    }
    pub fn request(&mut self, user: &str, cmd: Command, now: u64) -> Result<Value> {
        self.tick(now)?;
        if (cmd.action == "play") != cmd.play.is_some()
            || (cmd.action == "bluff") != cmd.bluff.is_some()
        {
            return Err("invalid");
        }
        let mut receipt = None;
        let w = self.wallets.get_mut(user).ok_or("unauthorized")?;
        if let Some(proof) = cmd.proof {
            w.import_report(proof, &self.keys[user])
                .map_err(|_| "proof")?;
        }
        if cmd.notice != 0 {
            if cmd.notice != NOTICE {
                return Err("notice");
            }
            w.accept().map_err(|_| "locked")?;
        }
        if cmd.action != "state" && w.status().notice_version != NOTICE {
            return Err("locked");
        }
        match cmd.action.as_str() {
            "state" | "bluff" => {}
            "play" => {
                let play = cmd.play.ok_or("invalid")?;
                // Desde a introdução da mesa compartilhada, só um recibo legado
                // pode ser consultado por play em Dragão x Tigre.
                if !w.has_receipt(&play.request_id) {
                    if play.game == DRAGON_TIGER {
                        return Err("invalid");
                    }
                    // Outra sessão não pode consumir o saldo prometido à mesa.
                    if self
                        .floor
                        .seats
                        .get(user)
                        .is_some_and(|s| !s.bets.is_empty() && !self.floor.tables[&s.table].done)
                    {
                        return Err("pending");
                    }
                }
                receipt = Some(w.play(play).map_err(|e| match e {
                    playtable_casino::economy::Error::Storage => "storage",
                    playtable_casino::economy::Error::Random => "random",
                    _ => "invalid",
                })?);
            }
            "join" => self.join(user, cmd.game, cmd.table, now)?,
            "watch" => match self.floor.seats.get(user) {
                // Uma consulta atrasada da sessão anterior não muda o jogo
                // da sessão ativa. A troca requer um ingresso explícito.
                Some(s) if self.floor.tables[&s.table].game != cmd.game => return Err("absent"),
                Some(_) => {}
                None => self.join(user, cmd.game, 0, now)?,
            },
            "leave" => {
                if let Some(s) = self.floor.seats.get(user)
                    && s.table == cmd.table
                    && self.floor.tables[&s.table].game == cmd.game
                {
                    self.save(Event::Leave {
                        user: user.into(),
                        at: now,
                        expired: false,
                    })?;
                }
            }
            "set" => {
                let s = self.floor.seats.get(user).ok_or("absent")?;
                let t = &self.floor.tables[&s.table];
                if s.table != cmd.table
                    || t.game != cmd.game
                    || t.start != cmd.round
                    || t.outcome.is_some()
                    || now >= t.start + CUTOFF
                {
                    return Err("closed");
                }
                if s.bets != cmd.bets {
                    if cmd.edit != s.edit {
                        return Err("stale");
                    }
                    if !cmd.bets.is_empty() {
                        match t.game {
                            TableGame::Roulette => w.validate(&cmd.bets),
                            TableGame::DragonTiger => w.validate_dragon(&cmd.bets),
                        }
                        .map_err(|_| "invalid")?;
                    }
                    self.save(Event::Select {
                        user: user.into(),
                        bets: cmd.bets,
                    })?;
                }
            }
            _ => return Err("invalid"),
        }
        let w = &self.wallets[user];
        let mut response = json!({"status":w.status()});
        if let Some(round) = receipt {
            response["receipt"] = json!(round);
        }
        if cmd.revision != Some(w.status().revision) || cmd.page > 0 {
            if cmd.revision != Some(w.status().revision) {
                response["recent"] = json!(w.recent_by_game());
            }
            response["history"] = json!(w.history(cmd.page));
            response["transactions"] = json!(w.transactions(cmd.page));
            response["page"] = json!(cmd.page);
        }
        if let Some(req) = cmd.bluff {
            response["bluff"] = self.bluff.request(user, req, now);
        } else if !matches!(cmd.action.as_str(), "state" | "leave" | "play") {
            let s = self.floor.seats.get_mut(user).ok_or("absent")?;
            s.seen = now;
            let t = &self.floor.tables[&s.table];
            let (pocket, deal) = match &t.outcome {
                None => ("", Value::Null),
                Some(Outcome::Pocket(n)) => (n.as_str(), Value::Null),
                Some(Outcome::Cards(c)) => ("", c.result()),
            };
            response["room"] = json!({"id":s.table,"game":t.game,"round":t.start,"ms":now.saturating_sub(t.start),
                "edit":s.edit,"bets":s.bets,"pocket":pocket,"deal":deal,
                "recent":t.recent, "tables":self.floor.available(t.game)});
        }
        Ok(response)
    }
    pub fn reject(&mut self) {
        self.rejected += 1;
    }
    pub fn metrics(&self, now: u64) -> Value {
        let mut simulations: BTreeMap<String, [u64; 3]> = BTreeMap::new();
        let mut games: BTreeMap<String, [u64; 5]> = BTreeMap::new();
        let mut types: BTreeMap<u64, [u64; 2]> = BTreeMap::new();
        let mut positions: BTreeMap<String, [u64; 2]> = BTreeMap::new();
        let options = roulette::options();
        let (mut earned, mut spent, mut paid, mut bets, mut balance) =
            (0u64, 0u64, 0u64, 0u64, 0u64);
        let (mut unlocked, mut accepted, mut players, mut wins, mut draws) = (0, 0, 0, 0, 0);
        let mut rewards = BTreeMap::new();
        let mut profiles = 0;
        let mut include = |w: &Wallet| {
            profiles += 1;
            let s = w.status();
            earned += s.earned;
            spent += s.spent;
            paid += s.paid;
            balance += s.balance;
            bets += s.rounds;
            unlocked += usize::from(s.unlocked_at.is_some());
            accepted += usize::from(s.notice_version == NOTICE);
            players += usize::from(s.rounds > 0);
            for r in w.reports() {
                let g = games.entry(r.game.clone()).or_default();
                g[0] += 1;
                g[1] += u64::from(r.win);
                g[2] += r.points;
                g[3] += u64::from(r.stage > 0);
                g[4] += u64::from(r.record);
            }
            w.aggregate_rewards(&mut rewards);
            for r in w.rounds() {
                wins += u64::from(r.net_cents() > 0);
                draws += u64::from(r.net_cents() == 0);
                let totals = simulations.entry(r.game.clone()).or_default();
                totals[0] += 1;
                totals[1] += r.stake;
                totals[2] += r.payout;
                if r.game != "roleta_americana" {
                    continue;
                }
                for (id, amount) in &r.bets {
                    for cell in [
                        types.entry(options[id] - 1).or_default(),
                        positions.entry(id.clone()).or_default(),
                    ] {
                        cell[0] += 1;
                        cell[1] += amount;
                    }
                }
            }
        };
        for wallet in self.wallets.values() {
            include(wallet);
        }
        // Descarregar perfis ociosos não pode remover sua contribuição histórica.
        // Lê apenas instalações já ativadas, uma por vez, na consulta administrativa.
        if let Ok(entries) = fs::read_dir(&self.profiles) {
            for entry in entries.flatten() {
                let id = entry.file_name();
                let id = id.to_string_lossy();
                if id.starts_with("i-")
                    && !self.wallets.contains_key(id.as_ref())
                    && entry.path().join("head").is_file()
                    && let Ok(wallet) = Wallet::open(&entry.path())
                {
                    include(&wallet);
                }
            }
        }
        let live: Vec<_> = self
            .floor
            .tables
            .iter()
            .map(|(&id, t)| {
                json!({"id":id,"game":t.game,"seats":self.floor.occupied(id),
            "ms":now.saturating_sub(t.start),"closed":t.done})
            })
            .collect();
        json!({"at":now,"usage":self.floor.usage,"live":live,"online":self.floor.seats.len(),
            "bluff":self.bluff.metrics(),
            "visitors":self.floor.usage.visitors.len(),"profiles":profiles,"unlocked":unlocked,
            "accepted":accepted,"players":players,"earned":earned,"spent":spent,"paid":paid,"balance":balance,
            "participations":bets,"wins":wins,"draws":draws,"losses":bets-wins-draws,
            "simulations":simulations,"games":games,"rewards":rewards,"types":types,"positions":positions,"rejected_since_start":self.rejected})
    }
}
