//! Cada rolo tem uma parada independente. A faixa vizinha mostrada na janela
//! é sempre a continuação da mesma tira, inclusive após uma rodada sem retorno.
use super::{Bets, Engine, Error, Result, Value, json, random_index};
use serde::Serialize;

pub(super) struct Slots;

struct Machine<const N: usize> {
    theme: &'static str,
    symbols: &'static [&'static str],
    // Deslocamento em relação ao centro de cada rolo. Zero é a linha central.
    lines: &'static [[isize; N]],
    full_line: &'static [u64],
    pair: u64,
}

const CLASSIC: Machine<3> = Machine {
    theme: "classic",
    symbols: &["cherry", "lemon", "bell", "diamond", "seven"],
    lines: &[[0, 0, 0]],
    full_line: &[8, 4, 12, 16, 40],
    pair: 2,
};

#[derive(Serialize)]
pub(super) struct Spin {
    symbols: Vec<&'static str>,
    multiplier: u64,
}

impl<const N: usize> Machine<N> {
    fn spin(&self, stops: [usize; N]) -> Spin {
        let multiplier = self
            .lines
            .iter()
            .map(|offsets| {
                let indices: [usize; N] = std::array::from_fn(|i| {
                    (stops[i] as isize + offsets[i]).rem_euclid(self.symbols.len() as isize)
                        as usize
                });
                if indices.iter().all(|&n| n == indices[0]) {
                    self.full_line[indices[0]]
                } else if indices[0] == indices[1] {
                    self.pair
                } else {
                    0
                }
            })
            .sum();
        Spin {
            symbols: stops.iter().map(|&i| self.symbols[i]).collect(),
            multiplier,
        }
    }

    fn draw(&self) -> Result<Spin> {
        let mut stops = [0; N];
        for i in &mut stops {
            *i = random_index(self.symbols.len())?;
        }
        Ok(self.spin(stops))
    }
}

impl Engine for Slots {
    const ID: &'static str = "caca_niqueis";
    const MAX_RETURN: u64 = 40;
    type Output = Spin;

    fn config() -> Value {
        json!({
            "theme": CLASSIC.theme,
            "symbols": CLASSIC.symbols,
            "lines": CLASSIC.lines,
            "triples": CLASSIC.full_line,
            "pair": CLASSIC.pair,
        })
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        if bets.len() != 1 || !bets.contains_key("stake") || !picks.is_empty() {
            return Err(Error::Invalid);
        }
        Ok(())
    }

    fn generate(_: &[u8]) -> Result<Spin> {
        CLASSIC.draw()
    }

    fn reconstruct(_: &[u8], result: &Value) -> Result<Spin> {
        let symbols: [&str; 3] =
            serde::Deserialize::deserialize(&result["symbols"]).map_err(|_| Error::Invalid)?;
        let mut stops = [0; 3];
        for (stop, symbol) in stops.iter_mut().zip(symbols) {
            *stop = CLASSIC
                .symbols
                .iter()
                .position(|&s| s == symbol)
                .ok_or(Error::Invalid)?;
        }
        Ok(CLASSIC.spin(stops))
    }

    fn payout_cents(bets: &Bets, outcome: &Spin) -> u64 {
        bets["stake"] * outcome.multiplier * 100
    }
}

pub(super) fn odds(stake: u64) -> super::odds::Section {
    let bets = Bets::from([("stake".into(), stake)]);
    let mut section = super::odds::Section::new("line", stake);
    let mut groups = std::collections::BTreeMap::new();
    let size = CLASSIC.symbols.len();
    for i in 0..size.pow(3) {
        let spin = CLASSIC.spin([i / (size * size), (i / size) % size, i % size]);
        let label = match spin.multiplier {
            0 => "other",
            m if m == CLASSIC.pair => "pair",
            _ => spin.symbols[0],
        };
        let paid = Slots::payout_cents(&bets, &spin);
        *groups.entry((paid, label)).or_insert(0) += 1;
    }
    for ((paid, label), count) in groups.into_iter().rev() {
        section.add(label, count, paid);
    }
    section
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn all_125_lines_pay_only_once_and_keep_the_original_symbols() {
        let bets = Bets::from([("stake".into(), 10)]);
        let mut total = 0;
        let mut pairs = 0;
        for a in 0..5 {
            for b in 0..5 {
                for c in 0..5 {
                    let spin = CLASSIC.spin([a, b, c]);
                    assert_eq!(spin.symbols, [a, b, c].map(|i| CLASSIC.symbols[i]));
                    let expected = match (a == b, b == c) {
                        (true, true) => [8, 4, 12, 16, 40][a],
                        (true, false) => 2,
                        _ => 0,
                    };
                    assert_eq!(Slots::payout_cents(&bets, &spin), expected * 1_000);
                    assert!(spin.multiplier <= Slots::MAX_RETURN);
                    pairs += usize::from(expected == 2);
                    total += spin.multiplier;
                }
            }
        }
        assert_eq!(pairs, 20);
        assert_eq!(total, 120); // 120 / 125 = 96% de retorno teórico.
    }

    #[test]
    fn different_reel_count_and_wrapping_lines_share_the_same_evaluator() {
        let machine = Machine {
            theme: "test",
            symbols: &["a", "b"],
            lines: &[[0; 5], [-1, 1, -1, 1, -1]],
            full_line: &[3, 5],
            pair: 1,
        };
        assert_eq!(machine.spin([0; 5]).multiplier, 8);
    }

    #[test]
    fn accepts_only_a_single_stake() {
        let mut bets = Bets::from([("stake".into(), 10)]);
        assert_eq!(Slots::validate(&bets, &[]), Ok(()));
        assert_eq!(Slots::validate(&bets, &[1]), Err(Error::Invalid));
        bets.insert("multiplier".into(), 40);
        assert_eq!(Slots::validate(&bets, &[]), Err(Error::Invalid));
        bets.remove("stake");
        assert_eq!(Slots::validate(&bets, &[]), Err(Error::Invalid));
    }
}
