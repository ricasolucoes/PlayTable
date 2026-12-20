//! Contrato dos simuladores. Nenhum motor tem acesso ao perfil ou ao saldo.
use crate::economy::{Bets, Error};
use serde_json::{Value, json};
mod baccarat;
mod deck;
mod dragon_tiger;
mod keno;
pub(crate) mod odds;
mod slots;
mod wheel;
pub use dragon_tiger::DragonCards;

type Result<T> = std::result::Result<T, Error>;

trait Engine {
    const ID: &'static str;
    const MAX_RETURN: u64;
    const RULES: u32 = 1;
    const PAYTABLE: u32 = 1;
    type Output: serde::Serialize;
    fn config() -> Value;
    fn validate(bets: &Bets, picks: &[u8]) -> Result<()>;
    fn generate(picks: &[u8]) -> Result<Self::Output>;
    /// Retorno bruto em centésimos de moeda virtual, sem arredondamento.
    fn payout_cents(bets: &Bets, outcome: &Self::Output) -> u64;
}

// A amostragem por rejeição evita favorecer índices baixos.
fn random_index(len: usize) -> Result<usize> {
    let n = u32::try_from(len)
        .ok()
        .filter(|v| *v > 0)
        .ok_or(Error::Invalid)?;
    let cutoff = n.wrapping_neg() % n;
    loop {
        let v = getrandom::u32().map_err(|_| Error::Random)?;
        if v >= cutoff {
            return Ok((v % n) as usize);
        }
    }
}

type Run = fn(&Bets, &[u8]) -> Result<(Value, u64)>;

pub(crate) struct Game {
    pub id: &'static str,
    pub max_return: u64,
    pub rules: u32,
    pub paytable: u32,
    config: fn() -> Value,
    pub validate: fn(&Bets, &[u8]) -> Result<()>,
    pub run: Run,
}

const fn game<E: Engine>() -> Game {
    Game {
        id: E::ID,
        max_return: E::MAX_RETURN,
        rules: E::RULES,
        paytable: E::PAYTABLE,
        config: E::config,
        validate: E::validate,
        run: |bets, picks| {
            let result = E::generate(picks)?;
            Ok((json!(result), E::payout_cents(bets, &result)))
        },
    }
}

struct Roulette;
pub(crate) const ROULETTE: &str = "roleta_americana";
impl Engine for Roulette {
    const ID: &'static str = ROULETTE;
    const MAX_RETURN: u64 = 36;
    type Output = &'static str;
    fn config() -> Value {
        json!({"pockets": crate::roulette::POCKETS.as_slice()})
    }
    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        let options = crate::roulette::options();
        if picks.is_empty() && bets.keys().all(|id| options.contains_key(id)) {
            Ok(())
        } else {
            Err(Error::Invalid)
        }
    }
    fn generate(_: &[u8]) -> Result<Self::Output> {
        crate::economy::random_pocket()
    }
    fn payout_cents(bets: &Bets, pocket: &Self::Output) -> u64 {
        crate::roulette::settle(bets, pocket, bets.values().sum())
            .expect("validated roulette")
            .1
            * 100
    }
}

static GAMES: &[Game] = &[
    game::<Roulette>(),
    game::<keno::Keno>(),
    game::<baccarat::Baccarat>(),
    game::<slots::Slots>(),
    game::<wheel::Wheel>(),
    game::<dragon_tiger::DragonTiger>(),
];

pub(crate) fn find(id: &str) -> Option<&'static Game> {
    GAMES.iter().find(|g| g.id == id)
}

pub(crate) fn configs() -> Value {
    let mut out = json!({});
    for g in GAMES {
        let mut config = (g.config)();
        config["rules_version"] = json!(g.rules);
        config["paytable_version"] = json!(g.paytable);
        config["minimum"] = json!(crate::economy::MIN_CHIP);
        out[g.id] = config;
    }
    out
}
