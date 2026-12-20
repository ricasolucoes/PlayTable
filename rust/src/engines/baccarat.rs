use super::deck::{self, Card, Deal, Shoe};
use super::{Bets, Engine, Error, Result, Value, json};

pub(super) struct Baccarat;

const SIDES: [&str; 2] = ["player", "banker"];
const DECKS: u8 = 8;

fn value(card: Card) -> u8 {
    if card.rank < 10 { card.rank } else { 0 }
}

fn score(hand: &[Card]) -> u8 {
    hand.iter().copied().map(value).sum::<u8>() % 10
}

fn banker_draws(total: u8, third: Option<u8>) -> bool {
    let Some(point) = third else {
        return total <= 5;
    };
    match total {
        0..=2 => true,
        3 => point != 8,
        4 => (2..=7).contains(&point),
        5 => (4..=7).contains(&point),
        6 => matches!(point, 6 | 7),
        _ => false,
    }
}

fn deal(mut draw: impl FnMut() -> Result<Card>) -> Result<Deal> {
    let (mut player, mut banker) = (vec![draw()?], vec![draw()?]);
    player.push(draw()?);
    banker.push(draw()?);
    let (p, b) = (score(&player), score(&banker));
    if p < 8 && b < 8 {
        if p <= 5 {
            player.push(draw()?);
        }
        if banker_draws(b, player.get(2).copied().map(value)) {
            banker.push(draw()?);
        }
    }
    let (p, b) = (score(&player), score(&banker));
    Ok(Deal::new(player, banker, p, b, SIDES))
}

impl Engine for Baccarat {
    const ID: &'static str = "baccarat";
    const MAX_RETURN: u64 = 9;
    type Output = Deal;

    fn config() -> Value {
        json!({"decks": DECKS, "returns_percent": {
            "player": 200, "banker": 195, "tie": 900
        }, "refund_percent": 100})
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        deck::validate(bets, picks, SIDES)
    }

    fn generate(_: &[u8]) -> Result<Deal> {
        let mut shoe = Shoe::new(DECKS);
        deal(|| shoe.draw())
    }

    fn reconstruct(_: &[u8], result: &Value) -> Result<Deal> {
        // As mãos são gravadas em separado. Refaça a ordem intercalada
        // e deixe deal decidir se a terceira carta de cada lado é válida.
        let mut cards = (0..3)
            .flat_map(|i| [result["left"].get(i), result["right"].get(i)])
            .flatten();
        deal(|| Card::read(cards.next().ok_or(Error::Invalid)?))
    }

    fn payout_cents(bets: &Bets, outcome: &Deal) -> u64 {
        let amount = |id: &str| bets.get(id).copied().unwrap_or_default();
        match outcome.winner {
            "player" => amount("player") * 200,
            "banker" => amount("banker") * 195,
            "tie" => (amount("tie") * 9 + amount("player") + amount("banker")) * 100,
            _ => unreachable!(),
        }
    }
}

// Jogador, Banqueiro, Empate. O teste abaixo enumera a sapata completa
// para que abrir a ajuda no telefone não exija um milhão de distribuições.
const DEAL_COUNTS: [u64; 3] = [
    2_230_518_282_592_256,
    2_292_252_566_437_888,
    475_627_426_473_216,
];

pub(super) fn odds(stake: u64, selection: Option<&Bets>) -> Vec<super::odds::Section> {
    super::odds::cards::<Baccarat>(stake, selection, SIDES, DEAL_COUNTS)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn card(rank: u8) -> Card {
        Card { rank, suit: 'S' }
    }

    #[test]
    fn odds_count_every_six_card_sequence_without_replacement() {
        let mut counts = [0_u64; 3];
        for mut index in 0..1_000_000 {
            // Se a mesa parar antes da sexta carta, todas as continuações
            // possíveis continuam contando para aquele mesmo resultado.
            let mut remaining = [4 * u64::from(DECKS); 10];
            remaining[0] *= 4;
            let mut weight = 1;
            let cards: [Card; 6] = std::array::from_fn(|_| {
                let point = index % 10;
                index /= 10;
                weight *= remaining[point];
                remaining[point] -= 1;
                card(if point == 0 { 10 } else { point as u8 })
            });
            let mut cards = cards.into_iter();
            let outcome = deal(|| Ok(cards.next().unwrap())).unwrap();
            let side = SIDES.iter().position(|s| *s == outcome.winner).unwrap_or(2);
            counts[side] += weight;
        }
        assert_eq!(counts, DEAL_COUNTS);
    }

    #[test]
    fn card_values_and_last_digit() {
        for rank in 1..=13 {
            assert_eq!(value(card(rank)), if rank > 9 { 0 } else { rank });
        }
        for a in 1..=9 {
            for b in 1..=9 {
                assert_eq!(score(&[card(a), card(b)]), (a + b) % 10);
            }
        }
    }

    #[test]
    fn all_initial_scores_third_cards_and_naturals() {
        // Gabarito independente. As colunas são o valor da terceira carta
        // do Jogador (0..9), as linhas são os pontos iniciais do Banqueiro.
        let table = [
            "1111111111",
            "1111111111",
            "1111111111",
            "1111111101",
            "0011111100",
            "0000111100",
            "0000001100",
            "0000000000",
            "0000000000",
            "0000000000",
        ];
        let bets = Bets::from([
            ("player".into(), 10),
            ("banker".into(), 20),
            ("tie".into(), 30),
        ]);
        for p in 0..10 {
            for b in 0..10 {
                for third in 0..10 {
                    let mut sequence = [
                        10,
                        10,
                        if p == 0 { 13 } else { p },
                        if b == 0 { 12 } else { b },
                        if third == 0 { 11 } else { third },
                        9,
                    ]
                    .into_iter();
                    let result = deal(|| Ok(card(sequence.next().unwrap()))).unwrap();
                    let natural = p >= 8 || b >= 8;
                    let player_draws = !natural && p < 6;
                    let banker_draws = !natural
                        && if player_draws {
                            table[b as usize].as_bytes()[third as usize] == b'1'
                        } else {
                            b < 6
                        };
                    assert_eq!(result.left.len(), 2 + usize::from(player_draws));
                    assert_eq!(result.right.len(), 2 + usize::from(banker_draws));
                    let left = (p + if player_draws { third } else { 0 }) % 10;
                    let extra = if player_draws { 9 } else { third };
                    let right = (b + if banker_draws { extra } else { 0 }) % 10;
                    assert_eq!((result.left_score, result.right_score), (left, right));
                    let (winner, paid) = if left > right {
                        ("player", 20)
                    } else if left < right {
                        ("banker", 39)
                    } else {
                        ("tie", 300)
                    };
                    assert_eq!(result.winner, winner);
                    assert_eq!(Baccarat::payout_cents(&bets, &result), paid * 100);
                }
            }
        }
    }

    #[test]
    fn exact_commission_and_valid_positions() {
        let banker_win = Deal::new(vec![], vec![], 1, 9, SIDES);
        for amount in 1..=10_000 {
            let bets = Bets::from([("banker".into(), amount)]);
            Baccarat::validate(&bets, &[]).unwrap();
            assert_eq!(Baccarat::payout_cents(&bets, &banker_win), amount * 195);
        }
        let bets = Bets::from([("player".into(), 10)]);
        assert_eq!(Baccarat::payout_cents(&bets, &banker_win), 0);
        assert!(Baccarat::validate(&bets, &[1]).is_err());
        assert!(Baccarat::validate(&Bets::from([("tiger".into(), 10)]), &[]).is_err());
    }
}
