use super::{Bets, Engine, Error, Result, Value, json, random_index};
use serde::Serialize;

pub(super) struct Wheel;

// Unidades de meio retorno, em sentido horário a partir da posição superior.
// O cliente recebe a sequência, nunca a escolhe nem a reproduz numa segunda tabela.
const SEGMENTS: [u8; 12] = [2, 0, 4, 1, 0, 2, 0, 8, 0, 1, 4, 0];

#[derive(Serialize)]
pub(super) struct Stop {
    segment: usize,
    half_units: u8,
}

impl Stop {
    fn at(segment: usize) -> Self {
        Self {
            segment,
            half_units: SEGMENTS[segment],
        }
    }
}

impl Engine for Wheel {
    const ID: &'static str = "roda_da_fortuna";
    const MAX_RETURN: u64 = 4;
    type Output = Stop;

    fn config() -> Value {
        json!({"segments": SEGMENTS})
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        if bets.len() != 1 || !picks.is_empty() || !bets.contains_key("stake") {
            return Err(Error::Invalid);
        }
        Ok(())
    }

    fn generate(_: &[u8]) -> Result<Stop> {
        Ok(Stop::at(random_index(SEGMENTS.len())?))
    }

    fn reconstruct(_: &[u8], result: &Value) -> Result<Stop> {
        let segment: usize =
            serde::Deserialize::deserialize(&result["segment"]).map_err(|_| Error::Invalid)?;
        if segment >= SEGMENTS.len() {
            return Err(Error::Invalid);
        }
        Ok(Stop::at(segment))
    }

    fn payout_cents(bets: &Bets, outcome: &Stop) -> u64 {
        bets["stake"] * u64::from(outcome.half_units) * 50
    }
}

pub(super) fn odds(stake: u64) -> super::odds::Section {
    let bets = Bets::from([("stake".into(), stake)]);
    let mut section = super::odds::Section::new("wheel", stake);
    let mut groups = std::collections::BTreeMap::new();
    for i in 0..SEGMENTS.len() {
        let paid = Wheel::payout_cents(&bets, &Stop::at(i));
        *groups.entry(paid).or_insert(0) += 1;
    }
    for (paid, count) in groups.into_iter().rev() {
        section.add("", count, paid);
    }
    section
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn twelve_equiprobable_sectors_with_exact_half_returns() {
        let bets = Bets::from([("stake".into(), 1)]);
        let mut payouts = Vec::new();
        for i in 0..SEGMENTS.len() {
            let stop = Stop::at(i);
            let config = Wheel::config();
            assert_eq!(config["segments"][stop.segment], stop.half_units);
            assert!(u64::from(stop.half_units) <= Wheel::MAX_RETURN * 2);
            payouts.push(Wheel::payout_cents(&bets, &stop));
        }
        payouts.sort_unstable();
        assert_eq!(payouts, [0, 0, 0, 0, 0, 50, 50, 100, 100, 200, 200, 400]);
        assert_eq!(payouts.iter().sum::<u64>(), 1100); // 11/12 de retorno teórico.
    }

    #[test]
    fn cannot_choose_a_segment_or_round_a_fraction() {
        let mut bets = Bets::from([("stake".into(), 10)]);
        assert_eq!(Wheel::validate(&bets, &[]), Ok(()));
        assert_eq!(Wheel::validate(&bets, &[7]), Err(Error::Invalid));
        bets.insert("stake".into(), 11);
        assert_eq!(Wheel::validate(&bets, &[]), Ok(()));
        assert_eq!(Wheel::payout_cents(&bets, &Stop::at(3)), 550);
        bets.insert("segment".into(), 7);
        assert_eq!(Wheel::validate(&bets, &[]), Err(Error::Invalid));
    }
}
