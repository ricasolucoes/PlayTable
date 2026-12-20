//! Keno 20/80. A linha n − 1 contém os retornos brutos para 0..=n acertos.
use super::{Bets, Engine, Error, Result, Value, json, random_index};

const BALLS: usize = 80;
const DRAW: usize = 20;
// Décimos de retorno bruto, convertidos em centésimos na liquidação.
const TENTHS: [&[u64]; 10] = [
    &[0, 38],
    &[0, 0, 158],
    &[0, 0, 32, 365],
    &[0, 0, 18, 74, 807],
    &[0, 0, 0, 69, 231, 1419],
    &[0, 0, 0, 34, 104, 518, 3990],
    &[0, 0, 0, 19, 58, 231, 1341, 7001],
    &[0, 0, 0, 0, 53, 159, 662, 3976, 15063],
    &[0, 0, 0, 0, 27, 108, 318, 1344, 8052, 30003],
    &[0, 0, 0, 0, 0, 83, 249, 1027, 4144, 24785, 50000],
];

pub(super) struct Keno;

#[derive(serde::Serialize)]
pub(super) struct Outcome {
    drawn: [u8; DRAW],
    hits: usize,
    multiplier_tenths: u64,
}

fn score(picks: &[u8], drawn: [u8; DRAW]) -> Outcome {
    let hits = picks.iter().filter(|n| drawn.contains(n)).count();
    Outcome {
        drawn,
        hits,
        multiplier_tenths: TENTHS[picks.len() - 1][hits],
    }
}

fn validate_numbers(numbers: &[u8]) -> Result<()> {
    for (i, n) in numbers.iter().enumerate() {
        if !(1..=BALLS as u8).contains(n) || numbers[..i].contains(n) {
            return Err(Error::Invalid);
        }
    }
    Ok(())
}

impl Engine for Keno {
    const ID: &'static str = "keno";
    const PAYTABLE: u32 = 2;
    const MAX_RETURN: u64 = 5000;
    type Output = Outcome;

    fn config() -> Value {
        json!({"multipliers_tenths": TENTHS})
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        if bets.len() != 1
            || !bets.contains_key("stake")
            || !(1..=TENTHS.len()).contains(&picks.len())
        {
            return Err(Error::Invalid);
        }
        validate_numbers(picks)
    }

    fn generate(picks: &[u8]) -> Result<Outcome> {
        // Fisher–Yates parcial. Após cada troca a bola sorteada sai do intervalo.
        let mut pool: [u8; BALLS] = std::array::from_fn(|i| (i + 1) as u8);
        let mut drawn = [0; DRAW];
        for (i, ball) in drawn.iter_mut().enumerate() {
            pool.swap(i, i + random_index(BALLS - i)?);
            *ball = pool[i];
        }
        Ok(score(picks, drawn))
    }

    fn reconstruct(picks: &[u8], result: &Value) -> Result<Outcome> {
        let drawn: [u8; DRAW] =
            serde::Deserialize::deserialize(&result["drawn"]).map_err(|_| Error::Invalid)?;
        validate_numbers(&drawn)?;
        Ok(score(picks, drawn))
    }

    fn payout_cents(bets: &Bets, outcome: &Outcome) -> u64 {
        bets["stake"] * outcome.multiplier_tenths * 10
    }
}

fn choose(n: u64, k: u64) -> u64 {
    (1..=k).fold(1, |v, i| v * (n + 1 - i) / i)
}

pub(super) fn odds(stake: u64) -> Vec<super::odds::Section> {
    let bets = Bets::from([("stake".into(), stake)]);
    let mut sections = Vec::new();
    for n in 1..=TENTHS.len() {
        let mut section = super::odds::Section::new(n, stake);
        // Fixamos o sorteio e contamos os bilhetes com k acertos.
        for k in (0..=n).rev() {
            let count =
                choose(DRAW as u64, k as u64) * choose((BALLS - DRAW) as u64, (n - k) as u64);
            let outcome = Outcome {
                drawn: [0; DRAW],
                hits: k,
                multiplier_tenths: TENTHS[n - 1][k],
            };
            section.add(k, count, Keno::payout_cents(&bets, &outcome));
        }
        sections.push(section);
    }
    sections
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    #[test]
    fn valid_tickets_draw_twenty_distinct_balls() {
        let bets = Bets::from([("stake".into(), 10)]);
        for n in 1..=10 {
            let picks: Vec<_> = (1..n).chain([80]).collect();
            Keno::validate(&bets, &picks).unwrap();
            let result = Keno::generate(&picks).unwrap();
            let balls: BTreeSet<u8> = result.drawn.into_iter().collect();
            assert_eq!(balls.len(), 20);
            assert!(balls.iter().all(|b| (1..=80).contains(b)));
            assert_eq!(
                result.hits,
                balls.intersection(&picks.into_iter().collect()).count()
            );
        }
        for picks in [
            &[][..],
            &[0],
            &[81],
            &[1, 80, 1],
            &[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
        ] {
            assert_eq!(Keno::validate(&bets, picks), Err(Error::Invalid));
        }
        let mut invalid = Bets::from([("red".into(), 10)]);
        assert_eq!(Keno::validate(&invalid, &[1]), Err(Error::Invalid));
        invalid.extend(bets);
        assert_eq!(Keno::validate(&invalid, &[1]), Err(Error::Invalid));
    }

    #[test]
    fn all_65_outcomes_and_exact_hypergeometric_returns() {
        let expected_totals: [u64; 10] = [
            760,
            30020,
            780900,
            15024915,
            228380076,
            2854751520,
            30178803900,
            275381607105,
            2203052818080,
            15641675005784,
        ];
        assert_eq!(Keno::PAYTABLE, 2);
        assert_eq!(crate::economy::MIN_CHIP, 1);
        let config = Keno::config();
        let mut cases = 0;
        for (index, total) in expected_totals.into_iter().enumerate() {
            let n = index as u64 + 1;
            let mut tickets = 0;
            let mut paid = 0;
            let mut previous = 0;
            assert_eq!(TENTHS[index].len(), index + 2);
            for k in 0..=n {
                let picks: Vec<_> = (1..=k as u8).chain(21..21 + (n - k) as u8).collect();
                let result = score(&picks, std::array::from_fn(|i| (i + 1) as u8));
                assert_eq!(result.hits, k as usize);
                let factor = result.multiplier_tenths;
                assert!(factor <= Keno::MAX_RETURN * 10);
                assert!(factor >= previous);
                previous = factor;
                assert_eq!(config["multipliers_tenths"][index][k as usize], factor);
                for stake in [1, 7, 10, 20, 30, 100, 1_000_000] {
                    let bets = Bets::from([("stake".into(), stake)]);
                    Keno::validate(&bets, &picks).unwrap();
                    assert_eq!(Keno::payout_cents(&bets, &result), stake * factor * 10);
                }
                let count = choose(20, k) * choose(60, n - k);
                tickets += count;
                paid += count * factor;
                cases += 1;
            }
            assert_eq!(tickets, choose(80, n));
            assert_eq!(paid, total);
            // |paid / (10 × tickets) − 19/20| ≤ 1/2000.
            assert!((2 * paid).abs_diff(19 * tickets) * 100 <= tickets, "n={n}");
        }
        assert_eq!(cases, 65);
    }
}
