use super::deck::{self, Card, Deal, Shoe};
use super::{Bets, Engine, Error, Result, Value, json};

pub(super) struct Baccarat;

const SIDES: [&str; 2] = ["player", "banker"];
const DECKS: u8 = 8;
const BANKER_UNIT: u64 = 20;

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
        json!({"decks": DECKS, "banker_unit": BANKER_UNIT, "returns_percent": {
            "player": 200, "banker": 195, "tie": 900
        }, "refund_percent": 100})
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        deck::validate(bets, picks, SIDES)?;
        if bets
            .get("banker")
            .is_some_and(|n| !n.is_multiple_of(BANKER_UNIT))
        {
            return Err(Error::Invalid);
        }
        Ok(())
    }

    fn generate(_: &[u8]) -> Result<Deal> {
        let mut shoe = Shoe::new(DECKS);
        deal(|| shoe.draw())
    }

    fn payout(bets: &Bets, outcome: &Deal) -> u64 {
        let amount = |id: &str| bets.get(id).copied().unwrap_or_default();
        match outcome.winner {
            "player" => amount("player") * 2,
            "banker" => amount("banker") / BANKER_UNIT * 39,
            "tie" => amount("tie") * 9 + amount("player") + amount("banker"),
            _ => unreachable!(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn card(rank: u8) -> Card {
        Card { rank, suit: 'S' }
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
                    assert_eq!(Baccarat::payout(&bets, &result), paid);
                }
            }
        }
    }

    #[test]
    fn exact_commission_and_valid_positions() {
        let banker_win = Deal::new(vec![], vec![], 1, 9, SIDES);
        for amount in (10..=10_000).step_by(10) {
            let bets = Bets::from([("banker".into(), amount)]);
            if amount % 20 == 0 {
                Baccarat::validate(&bets, &[]).unwrap();
                assert_eq!(Baccarat::payout(&bets, &banker_win) * 100, amount * 195);
            } else {
                assert_eq!(Baccarat::validate(&bets, &[]), Err(Error::Invalid));
            }
        }
        let bets = Bets::from([("player".into(), 10)]);
        assert_eq!(Baccarat::payout(&bets, &banker_win), 0);
        assert!(Baccarat::validate(&bets, &[1]).is_err());
        assert!(Baccarat::validate(&Bets::from([("tiger".into(), 10)]), &[]).is_err());
    }
}
