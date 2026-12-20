use godot::prelude::*;
use std::path::Path;

pub mod economy;
mod engines;
pub mod ledger;
pub mod roulette;

use economy::{Error, Wallet};

struct PlayTableCasino;

#[gdextension]
unsafe impl ExtensionLibrary for PlayTableCasino {}

/// Adaptador local. Não expõe ajuste, sorteio determinístico ou crédito livre.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct PlayTableWallet {
    inner: Option<Wallet>,
}

fn json(data: impl serde::Serialize) -> GString {
    GString::from(&serde_json::to_string(&data).unwrap_or_default())
}

#[godot_api]
impl PlayTableWallet {
    #[func]
    fn open_profile(&mut self, path: GString) -> bool {
        self.inner = None;
        self.inner = Wallet::open(Path::new(&path.to_string())).ok();
        self.inner.is_some()
    }

    #[func]
    fn snapshot(&self) -> GString {
        match self.inner.as_ref() {
            Some(w) if w.healthy => json(w.status()),
            _ => GString::new(),
        }
    }

    #[func]
    fn start_match(&mut self, game: GString) {
        if let Some(w) = &mut self.inner {
            w.begin(game.to_string());
        }
    }

    #[func]
    fn end_match(&mut self, payload: GString) -> bool {
        let Some(w) = &mut self.inner else {
            return false;
        };
        let Ok(result) = serde_json::from_str(&payload.to_string()) else {
            return false;
        };
        w.finish(result).is_ok()
    }

    #[func]
    fn report(&self, index: i64) -> GString {
        let Some(w) = &self.inner else {
            return GString::new();
        };
        let Ok(secret) = std::env::var("PLAYTABLE_DEVICE_KEY") else {
            return GString::new();
        };
        match w.report(index as usize, &secret) {
            Some(proof) => json(proof),
            None => GString::new(),
        }
    }

    #[func]
    fn draw_empty(&self) -> GString {
        GString::from(economy::random_pocket().unwrap_or_default())
    }

    #[func]
    fn spectator_deal(&self) -> GString {
        match economy::DragonCards::draw() {
            Ok(cards) => json(cards.result()),
            Err(_) => "{}".into(),
        }
    }

    #[func]
    fn confirm_notice(&mut self) -> bool {
        self.inner.as_mut().is_some_and(|w| w.accept().is_ok())
    }

    #[func]
    fn odds(&self, game: GString, stake: i64, selection: GString) -> GString {
        let bets = serde_json::from_str(&selection.to_string()).unwrap_or_default();
        json(engines::odds::sections(
            &game.to_string(),
            stake.try_into().unwrap_or_default(),
            &bets,
        ))
    }

    #[func]
    fn config(&self) -> GString {
        json(serde_json::json!({
            "notice": economy::NOTICE, "threshold": economy::UNLOCK_AT,
            "bets": roulette::options(), "pockets": roulette::POCKETS.as_slice(),
            "games": engines::configs(),
        }))
    }

    #[func]
    fn play(&mut self, payload: GString) -> GString {
        let request = serde_json::from_str(&payload.to_string()).map_err(|_| Error::Invalid);
        match request.and_then(|p| self.inner.as_mut().ok_or(Error::Storage)?.play(p)) {
            Ok(round) => json(round),
            Err(err) => json(serde_json::json!({"error": format!("{err:?}")})),
        }
    }

    #[func]
    fn spin(&mut self, payload: GString, revision: i64) -> GString {
        let Some(w) = &mut self.inner else {
            return GString::new();
        };
        let bets = serde_json::from_str(&payload.to_string()).map_err(|_| Error::Invalid);
        match bets.and_then(|b| w.spin(b, revision.try_into().map_err(|_| Error::Invalid)?)) {
            Ok(round) => json(round),
            Err(err) => json(serde_json::json!({"error": format!("{err:?}")})),
        }
    }

    #[func]
    fn recent(&self, game: GString) -> GString {
        match self.inner.as_ref() {
            Some(w) if w.healthy => json(w.recent(&game.to_string())),
            _ => "[]".into(),
        }
    }

    #[func]
    fn page(&self, rounds: bool, offset: i64) -> GString {
        let Some(w) = &self.inner else {
            return "[]".into();
        };
        let Ok(start) = usize::try_from(offset) else {
            return "[]".into();
        };
        if rounds {
            json(w.history(start))
        } else {
            json(w.transactions(start))
        }
    }
}
