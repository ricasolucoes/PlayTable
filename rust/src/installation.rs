//! Importação única. A chave privada do diário permanece no dispositivo.
//! A origem é o histórico autenticado local, nunca o saldo do save ou da nuvem.
use super::*;
use sha2::Digest;

pub fn installation_key(token: &str) -> String {
    format!(
        "{:x}",
        Sha256::digest(format!("PlayTable:reports:v1:{token}"))
    )
}

pub(super) enum Entry {
    Match(u64, usize),
    Notice(u64, u32),
    Round(usize),
    Unknown,
}

impl Entry {
    pub(super) fn from_event(event: &Event, s: &Status) -> Self {
        match (&event.report, event.notice, &event.round) {
            (Some(_), None, None) => Self::Match(event.timestamp, s.matches as usize),
            (None, Some(v), None) => Self::Notice(event.timestamp, v),
            (None, None, Some(_)) => Self::Round(s.rounds as usize),
            _ => Self::Unknown,
        }
    }
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
enum Activity {
    Match(u64, Match),
    Notice(u64, u32),
    Round(u64, Play, Value),
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Batch {
    pub start: u64,
    rows: Vec<Activity>,
    // A comparação inclui as frações, totais, desbloqueio, aceite e revisões.
    checksum: Option<String>,
}

fn checksum(status: &Status) -> String {
    format!(
        "{:x}",
        Sha256::digest(serde_json::to_vec(status).expect("status"))
    )
}

const PAGE: usize = 16;

impl Wallet {
    pub fn installation_token(&self) -> String {
        self.journal.installation_token()
    }

    // O último estado confirmado é separado das recompensas ainda sem rede.
    pub fn visible_status(&self) -> Status {
        let local = self.status();
        let Some(mut view) = self.confirmed.clone() else {
            return local.clone();
        };
        let pending = local.earned.saturating_sub(view.earned);
        view.balance += pending;
        view.earned += pending;
        view
    }

    pub fn is_online_profile(&self) -> bool {
        self.confirmed.is_some()
    }

    pub fn remember(&mut self, status: Status) -> Result<()> {
        let local = self.status();
        if status.revision
            < status
                .matches
                .saturating_add(status.rounds)
                .saturating_add(1)
            || status.matches > local.matches
            || status.rounds < local.rounds
            || status.earned > local.earned
            || status.notice_version != NOTICE
            || (status.matches == local.matches && status.earned != local.earned)
            || self
                .confirmed
                .as_ref()
                .is_some_and(|s| status.revision < s.revision || status.matches < s.matches)
        {
            return Err(Error::Stale);
        }
        if self.confirmed.as_ref() != Some(&status) {
            self.journal
                .cache(&serde_json::to_vec(&status).map_err(|_| Error::Storage)?)
                .map_err(|_| Error::Storage)?;
            self.confirmed = Some(status);
        }
        Ok(())
    }

    pub fn batch(&self, start: usize) -> Option<Batch> {
        if self.confirmed.is_some() || !self.healthy || self.status().notice_version != NOTICE {
            return None;
        }
        let remaining = self.state.timeline.get(start..)?;
        let mut bytes = 0;
        let mut rows = vec![];
        for entry in remaining.iter().take(PAGE) {
            let row = match *entry {
                Entry::Match(at, n) => Activity::Match(at, self.state.reports[n].clone()),
                Entry::Notice(at, v) => Activity::Notice(at, v),
                Entry::Round(n) => {
                    let r = &self.state.rounds[n];
                    Activity::Round(
                        r.timestamp,
                        Play {
                            game: r.game.clone(),
                            revision: r.id - 1,
                            request_id: r.request_id.clone(),
                            bets: r.bets.clone(),
                            picks: r.picks.clone(),
                            rules_version: r.rules_version,
                            paytable_version: r.paytable_version,
                        },
                        r.result.clone(),
                    )
                }
                Entry::Unknown => return None,
            };
            bytes += serde_json::to_vec(&row).ok()?.len();
            if bytes > 28 * 1024 {
                break;
            }
            rows.push(row);
        }
        if rows.is_empty() && !remaining.is_empty() {
            return None;
        }
        let checksum = (remaining.len() == rows.len()).then(|| checksum(self.status()));
        Some(Batch {
            start: start as u64,
            rows,
            checksum,
        })
    }

    /// Só para o diretório temporário do servidor. Nunca sobre perfis ativados.
    pub fn replay_batch(&mut self, batch: Batch) -> Result<bool> {
        if batch.start != self.status().revision || batch.rows.len() > PAGE {
            return Err(Error::Stale);
        }
        for row in batch.rows {
            match row {
                Activity::Match(at, result) => {
                    self.begin(result.game.clone());
                    self.finish_at(result, at)?;
                }
                Activity::Notice(at, NOTICE) if self.status().notice_version == 0 => {
                    self.accept_at(at)?
                }
                Activity::Notice(..) => return Err(Error::Invalid),
                Activity::Round(at, play, result) => {
                    let id = &play.request_id;
                    let valid = if play.game == ROULETTE {
                        id == &format!("spin:{}", play.revision)
                    } else {
                        id.len() == 32 && id.bytes().all(|c| c.is_ascii_hexdigit())
                    };
                    if !valid || self.has_receipt(id) {
                        return Err(Error::Invalid);
                    }
                    self.settle_at(play, None, at, |_, p| {
                        let cents = engines::replay(&p.game, &p.bets, &p.picks, &result)?;
                        Ok((result, cents))
                    })?;
                }
            }
        }
        let Some(expected) = batch.checksum else {
            return Ok(false);
        };
        if self.status().notice_version != NOTICE || checksum(self.status()) != expected {
            return Err(Error::Invalid);
        }
        Ok(true)
    }
}
