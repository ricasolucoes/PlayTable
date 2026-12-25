//! O cliente informa fatos da partida e posições. Valores, sorteio e liquidação
//! pertencem ao perfil local, independentemente do tempo da animação.
use crate::{
    engines::{self, ROULETTE},
    ledger::Journal,
    roulette,
};
use hmac::{Hmac, Mac};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::Sha256;
use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::io;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

#[path = "installation.rs"]
mod installation;
pub use installation::{Batch, installation_key};

#[cfg(test)]
#[path = "economy_tests.rs"]
mod tests;

pub const UNLOCK_AT: u64 = 10;
pub const NOTICE: u32 = 1;
pub(crate) const MIN_CHIP: u64 = 1;
// A ponte JSON do Godot lê números como doubles. Todos os valores no intervalo
// são inteiros exatos, e o serviço calcula exclusivamente com u64.
const MAX: u64 = (1 << 53) - 1;

struct Policy {
    completion: u64,
    victory: u64,
    stage: u64,
    objective: u64,
    record: u64,
    achievement: u64,
    points_per_coin: u64,
}
const REWARDS: Policy = Policy {
    completion: 1,
    victory: 3,
    stage: 2,
    objective: 2,
    record: 5,
    achievement: 5,
    points_per_coin: 100,
};

#[derive(Serialize, Deserialize, Default, Debug, Clone)]
#[serde(deny_unknown_fields)]
pub struct Match {
    pub game: String,
    pub win: bool,
    #[serde(default)]
    pub points: u64,
    #[serde(default)]
    pub stage: u32,
    #[serde(default)]
    pub record: bool,
    #[serde(default)]
    pub achievements: BTreeSet<String>,
    #[serde(default)]
    pub objectives: BTreeSet<String>,
}

pub type Bets = BTreeMap<String, u64>;
pub use engines::DragonCards;
pub const DRAGON_TIGER: &str = "dragon_tiger";

#[derive(Serialize, Deserialize, Debug, Clone)]
#[serde(deny_unknown_fields)]
pub struct Play {
    pub game: String,
    pub revision: u64,
    pub request_id: String,
    pub bets: Bets,
    pub picks: Vec<u8>,
    pub rules_version: u32,
    pub paytable_version: u32,
}

impl Play {
    fn roulette(revision: u64, bets: Bets, request_id: String) -> Self {
        Self {
            game: ROULETTE.into(),
            revision,
            request_id,
            bets,
            picks: vec![],
            rules_version: 1,
            paytable_version: 1,
        }
    }
}

fn legacy_game() -> String {
    ROULETTE.into()
}
fn first_version() -> u32 {
    1
}
fn completed() -> String {
    "completed".into()
}

#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct Round {
    #[serde(default = "legacy_game")]
    pub game: String,
    #[serde(default)]
    pub user_id: String,
    #[serde(default)]
    pub request_id: String,
    #[serde(default)]
    pub picks: Vec<u8>,
    #[serde(default)]
    pub result: Value,
    #[serde(default = "first_version")]
    pub rules_version: u32,
    #[serde(default = "first_version")]
    pub paytable_version: u32,
    #[serde(default = "completed")]
    pub state: String,
    #[serde(default)]
    pub completed_at: u64,
    #[serde(default)]
    pub net: i64,
    #[serde(default)]
    pub table_round: Option<String>,
    pub id: u64,
    pub timestamp: u64,
    pub bets: Bets,
    pub pocket: String,
    pub color: String,
    pub stake: u64,
    // payout e net continuam medindo moedas inteiras liberadas. A diferença
    // entre as frações inclui também a parte do prêmio menor que uma moeda.
    pub payout: u64,
    pub balance: u64,
    #[serde(default)]
    pub fraction_before: u8,
    #[serde(default)]
    pub fraction_after: u8,
}

impl Round {
    pub fn net_cents(&self) -> i64 {
        self.net * 100 + i64::from(self.fraction_after) - i64::from(self.fraction_before)
    }
}

#[derive(Serialize, Deserialize, Debug)]
pub struct Transaction {
    id: u64,
    timestamp: u64,
    kind: String,
    source: String,
    before: u64,
    after: u64,
    #[serde(default)]
    fraction_before: u8,
    #[serde(default)]
    fraction_after: u8,
    details: BTreeMap<String, u64>,
}

#[derive(Serialize, Deserialize)]
struct Event {
    #[serde(default)]
    report: Option<Match>,
    id: u64,
    timestamp: u64,
    transactions: Vec<Transaction>,
    notice: Option<u32>,
    round: Option<Round>,
    remainder: u64,
}

#[derive(Default, Serialize, Deserialize, PartialEq, Clone, Debug)]
pub struct Status {
    pub matches: u64,
    pub balance: u64,
    /// Centésimos acumulados de prêmios. Só moedas inteiras podem ser apostadas.
    pub fraction: u8,
    pub revision: u64,
    pub unlocked_at: Option<u64>,
    pub accepted_at: Option<u64>,
    pub notice_version: u32,
    pub rounds: u64,
    pub spent: u64,
    pub paid: u64,
    pub earned: u64,
    pub entries: u64,
}

#[derive(Default)]
struct State {
    timeline: Vec<installation::Entry>,
    receipts: BTreeMap<String, usize>,
    recent: BTreeMap<String, VecDeque<usize>>,
    reports: Vec<Match>,
    status: Status,
    transactions: Vec<Transaction>,
    rounds: Vec<Round>,
    claimed: BTreeSet<String>,
    remainder: u64,
}

impl State {
    fn apply(&mut self, event: Event) -> io::Result<()> {
        let s = &mut self.status;
        if event.id != s.revision + 1 {
            return Err(io::ErrorKind::InvalidData.into());
        }
        s.revision = event.id;
        self.timeline
            .push(installation::Entry::from_event(&event, s));
        if let Some(report) = event.report {
            self.reports.push(report);
            s.matches += 1;
        }
        if let Some(version) = event.notice {
            s.notice_version = version;
            s.accepted_at = Some(event.timestamp);
        }
        if let Some(mut round) = event.round {
            // Compatibilidade sem regravar nem reavaliar os eventos da roleta v1.
            if round.request_id.is_empty() {
                round.request_id = round.table_round.as_ref().map_or_else(
                    || format!("spin:{}", round.id - 1),
                    |k| format!("table:{k}"),
                );
                round.net = round.payout as i64 - round.stake as i64;
                round.completed_at = round.timestamp;
                round.result = json!(round.pocket);
            }
            if self
                .receipts
                .insert(round.request_id.clone(), self.rounds.len())
                .is_some()
            {
                return Err(io::ErrorKind::InvalidData.into());
            }
            s.rounds += 1;
            s.spent = s
                .spent
                .checked_add(round.stake)
                .ok_or(io::ErrorKind::InvalidData)?;
            s.paid = s
                .paid
                .checked_add(round.payout)
                .ok_or(io::ErrorKind::InvalidData)?;
            let recent = self.recent.entry(round.game.clone()).or_default();
            recent.push_front(self.rounds.len());
            recent.truncate(8);
            self.rounds.push(round);
        }
        for tx in event.transactions {
            if tx.before != s.balance
                || tx.fraction_before != s.fraction
                || tx.fraction_after >= 100
                || tx.after > MAX
                || tx.id != s.entries + 1
            {
                return Err(io::ErrorKind::InvalidData.into());
            }
            if tx.kind.ends_with("_reward") {
                let credit = tx
                    .after
                    .checked_sub(tx.before)
                    .ok_or(io::ErrorKind::InvalidData)?;
                s.earned = s
                    .earned
                    .checked_add(credit)
                    .ok_or(io::ErrorKind::InvalidData)?;
                if tx.kind != "game_reward" {
                    self.claimed.insert(tx.source.clone());
                }
            }
            s.balance = tx.after;
            s.fraction = tx.fraction_after;
            if s.balance >= UNLOCK_AT && s.unlocked_at.is_none() {
                s.unlocked_at = Some(event.timestamp);
            }
            s.entries += 1;
            self.transactions.push(tx);
        }
        self.remainder = event.remainder;
        Ok(())
    }
}

pub struct Wallet {
    journal: Journal,
    confirmed: Option<Status>,
    state: State,
    pub healthy: bool,
    match_started: Option<(String, u64)>,
}

#[derive(Debug, PartialEq)]
pub enum Error {
    Invalid,
    Locked,
    Stale,
    Insufficient,
    Rate,
    Storage,
    Random,
}
type Result<T> = std::result::Result<T, Error>;

fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs()
}

// Apenas os primeiros 228 bytes possíveis, seis para cada casa.
fn draw(mut byte: impl FnMut() -> Result<u8>) -> Result<&'static str> {
    loop {
        let b = byte()?;
        if b < 228 {
            return Ok(roulette::POCKETS[usize::from(b % 38)]);
        }
    }
}

pub fn random_pocket() -> Result<&'static str> {
    draw(|| getrandom::u32().map(|v| v as u8).map_err(|_| Error::Random))
}

#[derive(Serialize, Deserialize, Debug)]
#[serde(deny_unknown_fields)]
pub struct Proof {
    index: usize,
    result: Match,
    tag: [u8; 32],
}

fn authenticate(index: usize, result: &Match, secret: &str) -> Option<Hmac<Sha256>> {
    if secret.len() < 32 {
        return None;
    }
    let mut mac = Hmac::new_from_slice(secret.as_bytes()).ok()?;
    mac.update(b"PlayTable:match:v1:");
    mac.update(&serde_json::to_vec(&(index, result)).ok()?);
    Some(mac)
}

fn valid_id(id: &str) -> bool {
    (1..=96).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"_-:".contains(&b))
}

impl Wallet {
    pub fn open(path: &Path) -> io::Result<Self> {
        let mut state = State::default();
        let journal = Journal::open(path, |line| state.apply(serde_json::from_slice(line)?))?;
        let profile_id = journal.profile_id();
        for round in &mut state.rounds {
            if round.user_id.is_empty() {
                round.user_id.clone_from(&profile_id);
            } else if round.user_id != profile_id {
                return Err(io::ErrorKind::InvalidData.into());
            }
        }
        let confirmed = journal
            .cached()?
            .map(|b| serde_json::from_slice(&b))
            .transpose()?;
        Ok(Self {
            journal,
            confirmed,
            state,
            healthy: true,
            match_started: None,
        })
    }

    pub fn status(&self) -> &Status {
        &self.state.status
    }

    pub fn transactions(&self, offset: usize) -> Vec<&Transaction> {
        self.state
            .transactions
            .iter()
            .rev()
            .skip(offset)
            .take(20)
            .collect()
    }

    pub fn history(&self, offset: usize) -> Vec<&Round> {
        self.state
            .rounds
            .iter()
            .rev()
            .skip(offset)
            .take(20)
            .collect()
    }

    pub fn has_receipt(&self, request_id: &str) -> bool {
        self.state.receipts.contains_key(request_id)
    }

    pub fn recent(&self, game: &str) -> Vec<&Round> {
        self.state
            .recent
            .get(game)
            .into_iter()
            .flatten()
            .map(|i| &self.state.rounds[*i])
            .collect()
    }

    pub fn recent_by_game(&self) -> BTreeMap<&str, Vec<&Round>> {
        self.state
            .recent
            .keys()
            .map(|g| (g.as_str(), self.recent(g)))
            .collect()
    }

    fn new_event(&self) -> Event {
        Event {
            report: None,
            id: self.status().revision + 1,
            timestamp: now(),
            transactions: vec![],
            notice: None,
            round: None,
            remainder: self.state.remainder,
        }
    }

    fn post<'a>(
        &self,
        event: &'a mut Event,
        kind: &str,
        source: &str,
        amount: u64,
    ) -> Result<&'a mut Transaction> {
        let (before, fraction) = event
            .transactions
            .last()
            .map_or((self.status().balance, self.status().fraction), |t| {
                (t.after, t.fraction_after)
            });
        let after = if kind == "casino_debit" {
            before.checked_sub(amount).ok_or(Error::Insufficient)?
        } else {
            before
                .checked_add(amount)
                .filter(|v| *v <= MAX)
                .ok_or(Error::Invalid)?
        };
        event.transactions.push(Transaction {
            id: self.status().entries + event.transactions.len() as u64 + 1,
            timestamp: event.timestamp,
            kind: kind.into(),
            source: source.into(),
            before,
            after,
            fraction_before: fraction,
            fraction_after: fraction,
            details: BTreeMap::new(),
        });
        Ok(event
            .transactions
            .last_mut()
            .expect("transaction just added"))
    }

    fn commit(&mut self, event: Event) -> Result<()> {
        if !self.healthy {
            return Err(Error::Storage);
        }
        let bytes = serde_json::to_vec(&event).map_err(|_| Error::Storage)?;
        if self
            .journal
            .append(bytes)
            .and_then(|_| self.state.apply(event))
            .is_err()
        {
            // Falhas após rename têm desfecho incerto. Só reabrir o arquivo
            // autenticado pode determinar se a revisão foi confirmada.
            self.healthy = false;
            return Err(Error::Storage);
        }
        Ok(())
    }

    pub fn begin(&mut self, game: String) {
        self.match_started = Some((game, self.status().revision));
    }

    pub fn reports(&self) -> &[Match] {
        &self.state.reports
    }
    pub fn aggregate_rewards(&self, totals: &mut BTreeMap<String, u64>) {
        for t in &self.state.transactions {
            if t.kind == "game_reward" {
                for (k, v) in &t.details {
                    *totals.entry(k.clone()).or_default() += v;
                }
            } else if t.kind.ends_with("_reward") {
                *totals.entry(t.kind.clone()).or_default() += t.after - t.before;
            }
        }
    }
    pub fn rounds(&self) -> &[Round] {
        &self.state.rounds
    }

    // O dispositivo só assina fatos já confirmados no diário local.
    pub fn report(&self, index: usize, secret: &str) -> Option<Proof> {
        let result = self.state.reports.get(index)?.clone();
        let tag = authenticate(index, &result, secret)?
            .finalize()
            .into_bytes()
            .into();
        Some(Proof { index, result, tag })
    }

    pub fn import_report(&mut self, proof: Proof, secret: &str) -> Result<()> {
        authenticate(proof.index, &proof.result, secret)
            .ok_or(Error::Invalid)?
            .verify_slice(&proof.tag)
            .map_err(|_| Error::Invalid)?;
        if proof.index < self.state.reports.len() {
            return Ok(());
        }
        if proof.index != self.state.reports.len() {
            return Err(Error::Stale);
        }
        // O ritmo já foi conferido no aparelho, na hora da partida. Aqui chegam
        // juntas as de vários dias, e recusar travaria também as mesas.
        self.begin(proof.result.game.clone());
        self.record(proof.result, now(), false)
    }

    pub fn finish(&mut self, result: Match) -> Result<()> {
        self.finish_at(result, now())
    }

    fn finish_at(&mut self, result: Match, at: u64) -> Result<()> {
        self.record(result, at, true)
    }

    fn record(&mut self, result: Match, at: u64, paced: bool) -> Result<()> {
        let (game, revision) = self.match_started.take().ok_or(Error::Stale)?;
        if result.game != game
            || revision != self.status().revision
            || !valid_id(&game)
            || engines::find(&game).is_some()
            || result.points > 100_000
            || result.stage > 100_000
            || result.achievements.len() > 128
            || result.objectives.len() > 12
            || result
                .achievements
                .iter()
                .any(|id| !id.starts_with("ACH_") || !valid_id(id))
            || result
                .objectives
                .iter()
                .any(|id| !valid_id(id) || !(id.starts_with("daily:") || id.starts_with("weekly:")))
        {
            return Err(Error::Invalid);
        }
        let mut e = self.new_event();
        e.timestamp = at;
        // Persiste entre reaberturas, inclusive em mãos curtas de cartas.
        let recent = self
            .state
            .transactions
            .iter()
            .rev()
            .take_while(|t| e.timestamp.abs_diff(t.timestamp) < 60)
            .filter(|t| t.kind == "game_reward" && t.source == game)
            .take(20)
            .count();
        if paced && recent == 20 {
            return Err(Error::Rate);
        }
        let points = self.state.remainder + result.points;
        e.report = Some(result.clone());
        e.remainder = points % REWARDS.points_per_coin;
        let parts = BTreeMap::from([
            ("completion".into(), REWARDS.completion),
            ("victory".into(), u64::from(result.win) * REWARDS.victory),
            ("record".into(), u64::from(result.record) * REWARDS.record),
            (
                "stage".into(),
                u64::from(result.win && result.stage > 0) * REWARDS.stage,
            ),
            ("points".into(), points / REWARDS.points_per_coin),
        ]);
        let reward = parts.values().sum();
        self.post(&mut e, "game_reward", &game, reward)?.details = parts;
        for (ids, kind, amount) in [
            (
                result.achievements,
                "achievement_reward",
                REWARDS.achievement,
            ),
            (result.objectives, "objective_reward", REWARDS.objective),
        ] {
            for id in ids {
                if !self.state.claimed.contains(&id) {
                    self.post(&mut e, kind, &id, amount)?;
                }
            }
        }
        self.commit(e)
    }

    pub fn accept(&mut self) -> Result<()> {
        self.accept_at(now())
    }

    fn accept_at(&mut self, at: u64) -> Result<()> {
        if self.status().unlocked_at.is_none() {
            return Err(Error::Locked);
        }
        if self.status().notice_version == NOTICE {
            return Ok(());
        }
        let mut e = self.new_event();
        e.timestamp = at;
        e.notice = Some(NOTICE);
        self.commit(e)
    }

    pub fn spin(&mut self, bets: Bets, revision: u64) -> Result<Round> {
        self.settle(
            Play::roulette(revision, bets, format!("spin:{revision}")),
            None,
            |game, p| (game.run)(&p.bets, &p.picks),
        )
    }

    #[cfg(test)]
    fn spin_with(
        &mut self,
        bets: Bets,
        revision: u64,
        roll: impl FnOnce() -> Result<&'static str>,
    ) -> Result<Round> {
        self.settle(
            Play::roulette(revision, bets, format!("spin:{revision}")),
            None,
            |_, p| Self::roulette_result(p, roll()?),
        )
    }

    fn roulette_result(p: &Play, pocket: &str) -> Result<(Value, u64)> {
        let (_, payout) =
            roulette::settle(&p.bets, pocket, p.bets.values().sum()).ok_or(Error::Invalid)?;
        Ok((json!(pocket), payout * 100))
    }

    pub fn close_table(&mut self, bets: Bets, key: String, pocket: &str) -> Result<Round> {
        let p = Play::roulette(self.status().revision, bets, format!("table:{key}"));
        self.settle(p, Some(key), |_, p| Self::roulette_result(p, pocket))
    }

    pub fn close_dragon_table(
        &mut self,
        bets: Bets,
        key: String,
        cards: DragonCards,
    ) -> Result<Round> {
        let game = engines::find(DRAGON_TIGER).ok_or(Error::Invalid)?;
        let p = Play {
            game: DRAGON_TIGER.into(),
            revision: self.status().revision,
            request_id: format!("table:{key}"),
            bets,
            picks: vec![],
            rules_version: game.rules,
            paytable_version: game.paytable,
        };
        self.settle(p, Some(key), |_, p| Ok(cards.settle(&p.bets)))
    }

    pub fn play(&mut self, p: Play) -> Result<Round> {
        // A roleta em rede só pode ser liquidada pelo relógio da mesa.
        if p.game == ROULETTE
            || p.request_id.len() != 32
            || !p.request_id.bytes().all(|b| b.is_ascii_hexdigit())
        {
            return Err(Error::Invalid);
        }
        self.settle(p, None, |game, p| (game.run)(&p.bets, &p.picks))
    }

    fn settle(
        &mut self,
        p: Play,
        table_round: Option<String>,
        run: impl FnOnce(&engines::Game, &Play) -> Result<(Value, u64)>,
    ) -> Result<Round> {
        self.settle_at(p, table_round, now(), run)
    }

    fn settle_at(
        &mut self,
        p: Play,
        table_round: Option<String>,
        at: u64,
        run: impl FnOnce(&engines::Game, &Play) -> Result<(Value, u64)>,
    ) -> Result<Round> {
        let s = self.status();
        if self.confirmed.is_some() {
            return Err(Error::Locked);
        }
        if !self.healthy {
            return Err(Error::Storage);
        }
        if s.unlocked_at.is_none() || s.notice_version != NOTICE {
            return Err(Error::Locked);
        }
        if let Some(i) = self.state.receipts.get(&p.request_id) {
            let old = &self.state.rounds[*i];
            if old.game == p.game
                && old.bets == p.bets
                && old.picks == p.picks
                && old.table_round == table_round
                && old.rules_version == p.rules_version
                && old.paytable_version == p.paytable_version
                && (table_round.is_some() || Some(old.id) == p.revision.checked_add(1))
            {
                return Ok(old.clone());
            }
            return Err(Error::Stale);
        }
        if p.revision != s.revision {
            return Err(Error::Stale);
        }
        let game = engines::find(&p.game).ok_or(Error::Invalid)?;
        if (game.rules, game.paytable) != (p.rules_version, p.paytable_version) {
            return Err(Error::Invalid);
        }
        let stake = self.validate_play(game, &p.bets, &p.picks)?;
        let mut e = self.new_event();
        e.timestamp = at;
        if table_round.is_none()
            && self
                .state
                .rounds
                .iter()
                .rev()
                .nth(4)
                .is_some_and(|r| e.timestamp.abs_diff(r.timestamp) < 2)
        {
            return Err(Error::Rate);
        }
        // O teto de validate_play mantém o retorno <= MAX, inclusive ao
        // completar uma moeda. Em centésimos, MAX * 100 ainda cabe em u64.
        let (result, payout_cents) = run(game, &p)?;
        let accumulated = payout_cents + u64::from(s.fraction);
        let payout = accumulated / 100;
        let fraction_after = (accumulated % 100) as u8;
        let pocket = result.as_str().unwrap_or_default().to_owned();
        let reference = format!("{}:{}", p.game, e.id);
        self.post(&mut e, "casino_debit", &reference, stake)?;
        if payout_cents > 0 {
            self.post(&mut e, "casino_payout", &reference, payout)?
                .fraction_after = fraction_after;
        }
        let round = Round {
            game: p.game,
            request_id: p.request_id,
            user_id: self.journal.profile_id(),
            rules_version: game.rules,
            paytable_version: game.paytable,
            state: completed(),
            completed_at: e.timestamp,
            result,
            picks: p.picks,
            table_round,
            id: e.id,
            timestamp: e.timestamp,
            bets: p.bets,
            color: roulette::color(&pocket).into(),
            pocket,
            stake,
            payout,
            net: payout as i64 - stake as i64,
            balance: s.balance - stake + payout,
            fraction_before: s.fraction,
            fraction_after,
        };
        e.round = Some(round.clone());
        self.commit(e)?;
        Ok(round)
    }

    pub fn validate(&self, bets: &Bets) -> Result<u64> {
        self.validate_play(engines::find(ROULETTE).ok_or(Error::Invalid)?, bets, &[])
    }

    pub fn validate_dragon(&self, bets: &Bets) -> Result<u64> {
        self.validate_play(
            engines::find(DRAGON_TIGER).ok_or(Error::Invalid)?,
            bets,
            &[],
        )
    }

    fn validate_play(&self, game: &engines::Game, bets: &Bets, picks: &[u8]) -> Result<u64> {
        if bets.is_empty() {
            return Err(Error::Invalid);
        }
        (game.validate)(bets, picks)?;
        let balance = self.status().balance;
        let mut stake = 0;
        for &amount in bets.values() {
            if amount < MIN_CHIP {
                return Err(Error::Invalid);
            }
            if amount > balance - stake {
                return Err(Error::Insufficient);
            }
            stake += amount;
        }
        // Antes do sorteio, o pagamento máximo precisa caber na ponte JSON.
        if stake > (MAX - balance) / (game.max_return - 1) {
            return Err(Error::Invalid);
        }
        Ok(stake)
    }
}
