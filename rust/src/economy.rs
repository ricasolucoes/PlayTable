//! O cliente informa fatos da partida e posições. Valores, sorteio e liquidação
//! pertencem ao perfil local, independentemente do tempo da animação.
use crate::{ledger::Journal, roulette};
use hmac::{Hmac, Mac};
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use std::collections::{BTreeMap, BTreeSet};
use std::io;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

#[cfg(test)]
#[path = "economy_tests.rs"]
mod tests;

pub const UNLOCK_AT: u64 = 10;
pub const NOTICE: u32 = 1;
const MIN_CHIP: u64 = 10;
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

#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct Round {
    #[serde(default)]
    pub table_round: Option<String>,
    pub id: u64,
    pub timestamp: u64,
    pub bets: Bets,
    pub pocket: String,
    pub color: String,
    pub stake: u64,
    pub payout: u64,
    pub balance: u64,
}

#[derive(Serialize, Deserialize, Debug)]
pub struct Transaction {
    id: u64,
    timestamp: u64,
    kind: String,
    source: String,
    before: u64,
    after: u64,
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

#[derive(Default, Serialize)]
pub struct Status {
    pub matches: u64,
    pub balance: u64,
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
        if let Some(report) = event.report {
            self.reports.push(report);
            s.matches += 1;
        }
        if let Some(version) = event.notice {
            s.notice_version = version;
            s.accepted_at = Some(event.timestamp);
        }
        if let Some(round) = event.round {
            s.rounds += 1;
            s.spent = s
                .spent
                .checked_add(round.stake)
                .ok_or(io::ErrorKind::InvalidData)?;
            s.paid = s
                .paid
                .checked_add(round.payout)
                .ok_or(io::ErrorKind::InvalidData)?;
            self.rounds.push(round);
        }
        for tx in event.transactions {
            if tx.before != s.balance || tx.after > MAX || tx.id != s.entries + 1 {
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
        Ok(Self {
            journal,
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

    fn post(&self, event: &mut Event, kind: &str, source: &str, amount: u64) -> Result<()> {
        let before = event
            .transactions
            .last()
            .map_or(self.status().balance, |t| t.after);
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
            details: BTreeMap::new(),
        });
        Ok(())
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
        self.begin(proof.result.game.clone());
        self.finish(proof.result)
    }

    pub fn finish(&mut self, result: Match) -> Result<()> {
        let (game, revision) = self.match_started.take().ok_or(Error::Stale)?;
        if result.game != game
            || revision != self.status().revision
            || !valid_id(&game)
            || game == "roleta_americana"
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
        if recent == 20 {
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
        self.post(&mut e, "game_reward", &game, parts.values().sum())?;
        e.transactions[0].details = parts;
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
        if self.status().unlocked_at.is_none() {
            return Err(Error::Locked);
        }
        if self.status().notice_version == NOTICE {
            return Ok(());
        }
        let mut e = self.new_event();
        e.notice = Some(NOTICE);
        self.commit(e)
    }

    pub fn spin(&mut self, bets: Bets, revision: u64) -> Result<Round> {
        self.spin_with(bets, revision, random_pocket)
    }

    fn spin_with(
        &mut self,
        bets: Bets,
        revision: u64,
        roll: impl FnOnce() -> Result<&'static str>,
    ) -> Result<Round> {
        self.settle(bets, revision, None, roll)
    }

    pub fn close_table(&mut self, bets: Bets, key: String, pocket: &str) -> Result<Round> {
        if let Some(last) = self.state.rounds.last()
            && last.table_round.as_ref() == Some(&key)
        {
            return Ok(last.clone());
        }
        self.settle(bets, self.status().revision, Some(key), || Ok(pocket))
    }

    fn settle<'a>(
        &mut self,
        bets: Bets,
        revision: u64,
        table_round: Option<String>,
        roll: impl FnOnce() -> Result<&'a str>,
    ) -> Result<Round> {
        let s = self.status();
        if !self.healthy {
            return Err(Error::Storage);
        }
        if s.unlocked_at.is_none() || s.notice_version != NOTICE {
            return Err(Error::Locked);
        }
        if revision != s.revision {
            // Mesmo comando após interrupção: devolve o recibo, sem outro sorteio.
            if let Some(last) = self.state.rounds.last()
                && Some(last.id) == revision.checked_add(1)
                && last.bets == bets
            {
                return Ok(last.clone());
            }
            return Err(Error::Stale);
        }
        let stake = self.validate(&bets)?;
        let mut e = self.new_event();
        if self
            .state
            .rounds
            .iter()
            .rev()
            .nth(4)
            .is_some_and(|r| e.timestamp.abs_diff(r.timestamp) < 2)
        {
            return Err(Error::Rate);
        }
        let pocket = roll()?;
        let (_, payout) = roulette::settle(&bets, pocket, s.balance).ok_or(Error::Invalid)?;
        let round = Round {
            table_round,
            id: e.id,
            timestamp: e.timestamp,
            bets,
            pocket: pocket.into(),
            color: roulette::color(pocket).into(),
            stake,
            payout,
            balance: s.balance - stake + payout,
        };
        let reference = format!("roleta_americana:{}", e.id);
        self.post(&mut e, "casino_debit", &reference, stake)?;
        if payout > 0 {
            self.post(&mut e, "casino_payout", &reference, payout)?;
        }
        e.round = Some(round.clone());
        self.commit(e)?;
        Ok(round)
    }

    pub fn validate(&self, bets: &Bets) -> Result<u64> {
        let s = self.status();
        let options = roulette::options();
        if bets.is_empty() || bets.len() > options.len() {
            return Err(Error::Invalid);
        }
        let mut stake = 0;
        for (id, amount) in bets {
            if !options.contains_key(id) || *amount == 0 || !amount.is_multiple_of(MIN_CHIP) {
                return Err(Error::Invalid);
            }
            if *amount > s.balance - stake {
                return Err(Error::Insufficient);
            }
            stake += amount;
        }
        // Rejeitar antes do sorteio se até o maior pagamento possível exceder o teto.
        if s.balance + 35 * stake > MAX {
            return Err(Error::Invalid);
        }
        Ok(stake)
    }
}
