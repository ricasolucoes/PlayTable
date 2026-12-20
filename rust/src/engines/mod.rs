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
    /// Reconstrói o resultado só a partir das cartas, números ou símbolos sorteados.
    fn reconstruct(picks: &[u8], result: &Value) -> Result<Self::Output>;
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
    replay: fn(&Bets, &[u8], &Value) -> Result<u64>,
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
        replay: |bets, picks, result| {
            let outcome = E::reconstruct(picks, result)?;
            if result != &json!(outcome) {
                return Err(Error::Invalid);
            }
            Ok(E::payout_cents(bets, &outcome))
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
    fn reconstruct(_: &[u8], result: &Value) -> Result<Self::Output> {
        let pocket = result.as_str().ok_or(Error::Invalid)?;
        crate::roulette::POCKETS
            .into_iter()
            .find(|id| *id == pocket)
            .ok_or(Error::Invalid)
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

/// Após Wallet::validate_play, confere o recibo histórico e recalcula o
/// retorno bruto em centésimos, sem sortear de novo nem consultar o saldo.
pub(crate) fn replay(game: &str, bets: &Bets, picks: &[u8], result: &Value) -> Result<u64> {
    let engine = find(game).ok_or(Error::Invalid)?;
    (engine.replay)(bets, picks, result)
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

#[cfg(test)]
mod replay_tests {
    use super::*;

    #[test]
    fn all_engines_accept_their_own_receipts_and_reject_malformed_results() {
        for engine in GAMES {
            let key = match engine.id {
                ROULETTE => "00",
                "dragon_tiger" => "dragon",
                "baccarat" => "banker",
                _ => "stake",
            };
            let bets = Bets::from([(key.to_owned(), 7)]);
            let picks: &[u8] = if engine.id == "keno" { &[1, 80] } else { &[] };
            (engine.validate)(&bets, picks).unwrap();
            let check = |v: &Value| replay(engine.id, &bets, picks, v);
            for _ in 0..12 {
                let (mut result, gross) = (engine.run)(&bets, picks).unwrap();
                assert_eq!(check(&result), Ok(gross), "{}", engine.id);
                if result.is_object() {
                    result["extra"] = json!(true);
                    assert_eq!(check(&result), Err(Error::Invalid));
                }
            }
            for bad in [json!(null), json!(0), json!("37"), json!([]), json!({})] {
                assert_eq!(check(&bad), Err(Error::Invalid), "{}", engine.id);
            }
        }
        let bets = Bets::from([("00".to_owned(), 1)]);
        assert_eq!(replay(ROULETTE, &bets, &[], &json!("00")), Ok(3600));
        assert_eq!(replay(ROULETTE, &bets, &[], &json!("0")), Ok(0));
        assert_eq!(
            replay("unknown", &bets, &[], &json!("0")),
            Err(Error::Invalid)
        );
    }

    #[test]
    fn recomputes_card_scores_winner_and_third_card_rules() {
        let card = |rank: u8| json!({"rank": rank, "suit": "S"});
        let dragon = Bets::from([("dragon".into(), 1)]);
        let check = |v: &Value| replay("dragon_tiger", &dragon, &[], v);
        let mut pair = json!({
            "left": [card(7)], "right": [card(7)],
            "left_score": 7, "right_score": 7, "winner": "tie"
        });
        assert_eq!(check(&pair), Ok(50));
        for field in ["left", "right"] {
            for bad in [
                json!([]),
                json!([card(7), card(7)]),
                json!([{"rank": 7, "suit": "X"}]),
            ] {
                pair[field] = bad;
                assert_eq!(check(&pair), Err(Error::Invalid));
            }
            pair[field] = json!([card(7)]);
        }
        pair["winner"] = json!("dragon");
        assert_eq!(check(&pair), Err(Error::Invalid));
        pair["left"] = json!([card(14)]);
        pair["left_score"] = json!(14);
        assert_eq!(check(&pair), Err(Error::Invalid));

        let banker = Bets::from([("banker".into(), 1)]);
        let check = |v: &Value| replay("baccarat", &banker, &[], v);
        let mut hands = json!({
            "left": [card(3), card(3)], "right": [card(1), card(1), card(7)],
            "left_score": 6, "right_score": 9, "winner": "banker"
        });
        assert_eq!(check(&hands), Ok(195));
        hands["left_score"] = json!(7);
        assert_eq!(check(&hands), Err(Error::Invalid));
        hands["left"] = json!([card(3), card(3), card(1)]);
        assert_eq!(check(&hands), Err(Error::Invalid));
        hands["left"] = json!([card(3), card(4)]);
        hands["right"] = json!([card(1), card(1)]);
        hands["right_score"] = json!(2);
        hands["winner"] = json!("player");
        assert_eq!(check(&hands), Err(Error::Invalid));
    }

    #[test]
    fn rejects_invented_values_even_when_the_amount_would_match() {
        let stake = Bets::from([("stake".into(), 1)]);
        let check = |v: &Value| replay("keno", &stake, &[1], v);
        let mut keno = json!({
            "drawn": (1..=20).collect::<Vec<_>>(), "hits": 1, "multiplier_tenths": 38
        });
        assert_eq!(check(&keno), Ok(380));
        for n in [0, 2, 81] {
            keno["drawn"][19] = json!(n);
            assert_eq!(check(&keno), Err(Error::Invalid));
        }
        keno["drawn"][19] = json!(20);
        keno["hits"] = json!(0);
        assert_eq!(check(&keno), Err(Error::Invalid));
        let check = |v: &Value| replay("caca_niqueis", &stake, &[], v);
        for (symbols, multiplier) in [
            (json!(["bell", "bell", "unknown"]), 2),
            (json!(["bell", "bell"]), 2),
            (json!(["bell", "bell", "bell"]), 40),
        ] {
            assert_eq!(
                check(&json!({ "symbols": symbols, "multiplier": multiplier })),
                Err(Error::Invalid)
            );
        }
        let check = |v: &Value| replay("roda_da_fortuna", &stake, &[], v);
        assert_eq!(check(&json!({"segment": 3, "half_units": 1})), Ok(50));
        for segment in [json!(-1), json!(12), json!(u64::MAX), json!(0)] {
            assert_eq!(
                check(&json!({"segment": segment, "half_units": 1})),
                Err(Error::Invalid)
            );
        }
    }
}
