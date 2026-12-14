//! Roleta americana de dois zeros. Todas as quantias são moedas inteiras.
use std::collections::BTreeMap;
use std::sync::LazyLock;

/// Ordem horária da roda. Os dois zeros são casas distintas.
pub const POCKETS: [&str; 38] = [
    "0", "28", "9", "26", "30", "11", "7", "20", "32", "17", "5", "22", "34", "15", "3", "24",
    "36", "13", "1", "00", "27", "10", "25", "29", "12", "8", "19", "31", "18", "6", "21", "33",
    "16", "4", "23", "35", "14", "2",
];

const RED: [u8; 18] = [
    1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36,
];

// A mesma tabela oferece as opções à interface e valida as apostas na liquidação.
static OPTIONS: LazyLock<BTreeMap<String, u64>> = LazyLock::new(|| {
    let mut table = BTreeMap::new();
    for pocket in POCKETS {
        table.insert(pocket.to_owned(), 36);
    }

    // Na cabeceira, o 0 toca 1 e 2, e o 00 toca 2 e 3.
    for pair in ["0-00", "0-1", "0-2", "00-2", "00-3"] {
        table.insert(pair.to_owned(), 18);
    }
    for trio in ["0-1-2", "0-00-2", "00-2-3"] {
        table.insert(trio.to_owned(), 12);
    }
    table.insert("0-00-1-2-3".to_owned(), 7);

    for a in (1..=34).step_by(3) {
        let (b, c) = (a + 1, a + 2);
        table.insert(format!("{a}-{b}"), 18);
        table.insert(format!("{b}-{c}"), 18);
        table.insert(format!("{a}-{b}-{c}"), 12);
        if c == 36 {
            break;
        }

        // Pares, quadras e linha dupla entre esta fileira e a seguinte.
        let (d, e, f) = (a + 3, a + 4, a + 5);
        table.insert(format!("{a}-{d}"), 18);
        table.insert(format!("{b}-{e}"), 18);
        table.insert(format!("{c}-{f}"), 18);
        table.insert(format!("{a}-{b}-{d}-{e}"), 9);
        table.insert(format!("{b}-{c}-{e}-{f}"), 9);
        table.insert(format!("{a}-{b}-{c}-{d}-{e}-{f}"), 6);
    }

    for id in ["red", "black", "odd", "even", "low", "high"] {
        table.insert(id.to_owned(), 2);
    }
    for i in 1..=3 {
        table.insert(format!("dozen{i}"), 3);
        table.insert(format!("column{i}"), 3);
    }
    table
});

/// Multiplicadores brutos, já incluindo a devolução da aposta vencedora.
pub fn options() -> BTreeMap<String, u64> {
    OPTIONS.clone()
}

/// Cor da casa na roda e na mesa, ou string vazia para uma casa desconhecida.
pub fn color(pocket: &str) -> &'static str {
    match pocket {
        "0" | "00" => "green",
        _ if !POCKETS.contains(&pocket) => "",
        _ if pocket.parse::<u8>().is_ok_and(|n| RED.contains(&n)) => "red",
        _ => "black",
    }
}

fn wins(id: &str, pocket: &str) -> bool {
    // Nas internas, a comparação textual preserva a distinção entre 0 e 00.
    if id.starts_with(|c: char| c.is_ascii_digit()) {
        return id.split('-').any(|p| p == pocket);
    }
    if matches!(pocket, "0" | "00") {
        return false;
    }
    let Ok(n) = pocket.parse::<u8>() else {
        return false;
    };
    match id {
        "red" => RED.contains(&n),
        "black" => !RED.contains(&n),
        "odd" => n % 2 == 1,
        "even" => n.is_multiple_of(2),
        "low" => n <= 18,
        "high" => n >= 19,
        "dozen1" => n <= 12,
        "dozen2" => (13..=24).contains(&n),
        "dozen3" => n >= 25,
        "column1" => n % 3 == 1,
        "column2" => n % 3 == 2,
        "column3" => n.is_multiple_of(3),
        _ => false,
    }
}

/// Devolve (total apostado, retorno bruto). Uma aposta inválida rejeita a rodada inteira.
pub fn settle(bets: &BTreeMap<String, u64>, pocket: &str, balance: u64) -> Option<(u64, u64)> {
    if bets.is_empty() || bets.len() > OPTIONS.len() || !POCKETS.contains(&pocket) {
        return None;
    }
    let mut stake = 0u64;
    let mut payout = 0u64;
    for (id, &amount) in bets {
        let multiplier = *OPTIONS.get(id)?;
        stake = stake.checked_add(amount)?;
        if amount == 0 || stake > balance {
            return None;
        }
        if wins(id, pocket) {
            payout = payout.checked_add(amount.checked_mul(multiplier)?)?;
        }
    }
    (balance - stake).checked_add(payout)?;
    Some((stake, payout))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    #[test]
    fn wheel_and_table_are_complete() {
        let mut expected: BTreeSet<_> = (0..=36).map(|n| n.to_string()).collect();
        expected.insert("00".into());
        assert_eq!(
            POCKETS
                .map(String::from)
                .into_iter()
                .collect::<BTreeSet<_>>(),
            expected
        );
        assert_eq!((POCKETS[0], POCKETS[19]), ("0", "00"));
        for (index, pocket) in POCKETS.into_iter().enumerate() {
            let expected = match index {
                0 | 19 => "green",
                i if i % 2 == 1 => "black",
                _ => "red",
            };
            assert_eq!(color(pocket), expected, "{pocket}");
        }

        let table = options();
        let mut counts = BTreeMap::new();
        for &multiplier in table.values() {
            *counts.entry(multiplier).or_default() += 1;
        }
        assert_eq!(
            counts,
            BTreeMap::from([
                (36, 38),
                (18, 62),
                (12, 15),
                (9, 22),
                (7, 1),
                (6, 11),
                (3, 6),
                (2, 6),
            ])
        );
        for id in [
            "0-00",
            "0-1",
            "0-2",
            "00-2",
            "00-3",
            "0-00-2",
            "0-1-2",
            "00-2-3",
            "0-00-1-2-3",
        ] {
            assert!(table.contains_key(id), "{id}");
        }
    }

    #[test]
    fn every_bet_on_every_pocket() {
        // Referência independente para as externas. Depois do 0 vem o preto
        // (28), depois do 00 vem o vermelho (27).
        for (id, multiplier) in options() {
            let bet = BTreeMap::from([(id.clone(), 3)]);
            let mut total = 0;
            for (index, pocket) in POCKETS.into_iter().enumerate() {
                let hit = if multiplier > 3 {
                    id.split('-').any(|p| p == pocket)
                } else if matches!(pocket, "0" | "00") {
                    false
                } else {
                    let n = pocket.parse::<u8>().unwrap();
                    [
                        if index % 2 == 1 { "black" } else { "red" }.to_owned(),
                        if n % 2 == 1 { "odd" } else { "even" }.to_owned(),
                        if n < 19 { "low" } else { "high" }.to_owned(),
                        format!("dozen{}", n.div_ceil(12)),
                        format!("column{}", (n + 2) % 3 + 1),
                    ]
                    .contains(&id)
                };
                let expected = if hit { multiplier * 3 } else { 0 };
                assert_eq!(
                    settle(&bet, pocket, 3),
                    Some((3, expected)),
                    "{id} em {pocket}"
                );
                total += expected;
            }
            // A cesta retorna 5 x 7, todas as outras apostas retornam 36.
            assert_eq!(total, if id == "0-00-1-2-3" { 105 } else { 108 }, "{id}");
        }
    }

    #[test]
    fn overlapping_bets_share_one_debit_and_add_all_winnings() {
        let bets = BTreeMap::from([
            ("00".into(), 4),
            ("0".into(), 2),
            ("0-00".into(), 1),
            ("0-00-1-2-3".into(), 3),
            ("even".into(), 2),
        ]);
        assert_eq!(settle(&bets, "00", 12), Some((12, 183)));
        assert_eq!(settle(&bets, "0", 12), Some((12, 111)));
        assert_eq!(settle(&bets, "2", 12), Some((12, 25)));
        assert_eq!(settle(&bets, "5", 12), Some((12, 0)));
        assert_eq!(settle(&bets, "00", 11), None);
    }

    #[test]
    fn rejects_invalid_inputs_even_alongside_a_winner() {
        assert_eq!(settle(&BTreeMap::new(), "1", 100), None);
        let mut bets = BTreeMap::from([("1".into(), 1)]);
        assert_eq!(settle(&bets, "1", 0), None);
        for id in [
            "", "000", "01", "+1", " 1", "37", "1-1", "2-1", "3-4", "0-3", "00-1", "2-3-4",
            "1-2-3-4", "RED", "column0",
        ] {
            assert_eq!(color(id), "");
            assert_eq!(settle(&bets, id, 100), None);
            bets.insert(id.into(), 1);
            assert_eq!(settle(&bets, "1", 100), None, "{id}");
            bets.remove(id);
        }
        bets.insert("black".into(), 0);
        assert_eq!(settle(&bets, "1", 100), None);
    }

    #[test]
    fn amounts_must_fit_at_each_step() {
        let max = u64::MAX;
        let stake_overflow = BTreeMap::from([("1".into(), max), ("2".into(), 1)]);
        let product_overflow = BTreeMap::from([("1".into(), max / 36 + 1)]);
        let payout_overflow = BTreeMap::from([("red".into(), max / 3), ("odd".into(), max / 3)]);
        let final_overflow = BTreeMap::from([("red".into(), 1)]);
        assert_eq!(settle(&stake_overflow, "0", max), None);
        assert_eq!(settle(&product_overflow, "1", max), None);
        assert_eq!(settle(&payout_overflow, "1", max), None);
        assert_eq!(settle(&final_overflow, "1", max), None);
        assert_eq!(settle(&final_overflow, "1", max - 1), Some((1, 2)));
    }
}
