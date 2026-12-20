//! Distribuições exatas para a ajuda. Não sorteiam, não consultam a carteira
//! e usam a liquidação do próprio jogo, inclusive em apostas sobrepostas.
use super::{Bets, Engine, ROULETTE, baccarat, deck::Deal, dragon_tiger, keno, slots, wheel};
use crate::roulette;
use serde::Serialize;
use std::collections::BTreeMap;

#[derive(Serialize)]
pub(crate) struct Section {
    id: String,
    stake: u64,
    rows: Vec<Row>,
}

#[derive(Serialize)]
struct Row {
    event: String,
    count: u64,
    // Centésimos podem exceder o limite inteiro exato do JSON do Godot.
    cents: String,
}

impl Section {
    pub(super) fn new(id: impl ToString, stake: u64) -> Self {
        Self {
            id: id.to_string(),
            stake,
            rows: Vec::new(),
        }
    }

    pub(super) fn add(&mut self, event: impl ToString, count: u64, cents: u64) {
        self.rows.push(Row {
            event: event.to_string(),
            count,
            cents: cents.to_string(),
        });
    }
}

pub(crate) fn sections(game: &str, stake: u64, bets: &Bets) -> Vec<Section> {
    let Some(engine) = super::find(game) else {
        return vec![];
    };
    let limit = ((1 << 53) - 1) / engine.max_return;
    if stake == 0 || stake > limit {
        return vec![];
    }
    let selection = (bets.len() > 1
        && bets.values().all(|&value| value > 0)
        && bets
            .values()
            .try_fold(limit, |left, &n| left.checked_sub(n))
            .is_some()
        && (engine.validate)(bets, &[]).is_ok())
    .then_some(bets);
    match game {
        ROULETTE => roulette_sections(stake, selection),
        baccarat::Baccarat::ID => baccarat::odds(stake, selection),
        dragon_tiger::DragonTiger::ID => dragon_tiger::odds(stake, selection),
        keno::Keno::ID => keno::odds(stake),
        slots::Slots::ID => vec![slots::odds(stake)],
        wheel::Wheel::ID => vec![wheel::odds(stake)],
        _ => vec![],
    }
}

fn roulette_sections(stake: u64, selection: Option<&Bets>) -> Vec<Section> {
    let mut sections = Vec::new();
    let describe = |id: &str, bets: &Bets| {
        let total = bets.values().sum();
        let mut section = Section::new(id, total);
        let mut groups = BTreeMap::new();
        for pocket in roulette::POCKETS {
            let (_, paid) = roulette::settle(bets, pocket, total).expect("validated bets");
            groups.entry(paid).or_insert_with(Vec::new).push(pocket);
        }
        for (paid, pockets) in groups.into_iter().rev() {
            let label = if id == "selection" {
                pockets.join(", ")
            } else {
                String::new()
            };
            section.add(label, pockets.len() as u64, paid * 100);
        }
        section
    };
    if let Some(bets) = selection {
        sections.push(describe("selection", bets));
    }
    // Todas as posições de um mesmo multiplicador cobrem a mesma quantidade
    // de casas. Usamos uma aposta real de cada tipo, inclusive a cesta de 5.
    let mut examples = BTreeMap::new();
    for (id, multiplier) in roulette::options() {
        examples.entry(multiplier).or_insert(id);
    }
    for (multiplier, id) in examples.into_iter().rev() {
        sections.push(describe(
            &multiplier.to_string(),
            &Bets::from([(id, stake)]),
        ));
    }
    sections
}

pub(super) fn cards<E: Engine<Output = Deal>>(
    stake: u64,
    selection: Option<&Bets>,
    sides: [&'static str; 2],
    counts: [u64; 3],
) -> Vec<Section> {
    let describe = |id: &str, bets: &Bets| {
        let mut section = Section::new(id, bets.values().sum());
        for ((left, right), count) in [(2, 1), (1, 2), (1, 1)].into_iter().zip(counts) {
            let deal = Deal::new(vec![], vec![], left, right, sides);
            section.add(deal.winner, count, E::payout_cents(bets, &deal));
        }
        section
    };
    let mut sections = Vec::new();
    if let Some(bets) = selection {
        sections.push(describe("selection", bets));
    }
    for id in [sides[0], sides[1], "tie"] {
        sections.push(describe(id, &Bets::from([(id.into(), stake)])));
    }
    sections
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frequencies(section: &Section) -> Vec<(u64, u64)> {
        section
            .rows
            .iter()
            .map(|r| (r.cents.parse().unwrap(), r.count))
            .collect()
    }

    #[test]
    fn roulette_includes_basket_double_zero_and_overlapping_positions() {
        let bets = Bets::from([("00".into(), 1), ("0-00".into(), 2), ("red".into(), 1)]);
        let table = sections(ROULETTE, 1, &bets);
        assert_eq!(table.len(), 9);
        assert_eq!(table[0].stake, 4);
        assert_eq!(table[0].rows[0].event, "00");
        assert_eq!(
            frequencies(&table[0]),
            [(7200, 1), (3600, 1), (200, 18), (0, 18)]
        );
        for (section, hits) in table[1..].iter().zip([1, 2, 3, 4, 5, 6, 12, 18]) {
            let multiplier = section.id.parse::<u64>().unwrap();
            assert_eq!(
                frequencies(section),
                [(multiplier * 100, hits), (0, 38 - hits)]
            );
        }
        let invalid = Bets::from([("00".into(), u64::MAX), ("0".into(), 1)]);
        assert_eq!(sections(ROULETTE, 1, &invalid).len(), 8);
    }

    #[test]
    fn wheel_and_slots_detail_every_stop_and_line() {
        let wheel = sections("roda_da_fortuna", 1, &Bets::new());
        assert_eq!(
            frequencies(&wheel[0]),
            [(400, 1), (200, 2), (100, 2), (50, 2), (0, 5)]
        );
        let slots = sections("caca_niqueis", 1, &Bets::new());
        assert_eq!(
            frequencies(&slots[0]),
            [
                (4000, 1),
                (1600, 1),
                (1200, 1),
                (800, 1),
                (400, 1),
                (200, 20),
                (0, 100)
            ]
        );
    }

    #[test]
    fn card_bets_include_partial_losses_refunds_and_commission() {
        let both = Bets::from([("dragon".into(), 1), ("tiger".into(), 1)]);
        let dt = sections("dragon_tiger", 1, &both);
        assert_eq!(frequencies(&dt[0]), [(200, 192), (200, 192), (100, 31)]);
        assert_eq!(frequencies(&dt[1]), [(200, 192), (0, 192), (50, 31)]);
        assert_eq!(frequencies(&dt[3]), [(0, 192), (0, 192), (900, 31)]);
        let b = sections("baccarat", 1, &Bets::new());
        assert_eq!(b[1].id, "banker");
        assert_eq!(b[1].rows[1].cents, "195");
        assert_eq!(b[1].rows[2].cents, "100");
        assert_eq!(b[2].rows[2].cents, "900");
    }

    #[test]
    fn keno_rows_match_counts_for_a_fixed_ticket_over_all_draws() {
        fn choose(n: u128, k: u128) -> u128 {
            (1..=k).fold(1, |v, i| v * (n + 1 - i) / i)
        }
        let table = sections("keno", 1, &Bets::new());
        assert_eq!(table.len(), 10);
        for (i, ticket) in table.iter().enumerate() {
            let n = (i + 1) as u128;
            assert_eq!(ticket.rows.len(), i + 2);
            for (row, k) in ticket.rows.iter().zip((0..=n).rev()) {
                let favorable = choose(n, k) * choose(80 - n, 20 - k);
                assert_eq!(
                    u128::from(row.count) * choose(80, 20),
                    favorable * choose(80, n)
                );
                assert_eq!(row.event, k.to_string());
            }
        }
    }
}
