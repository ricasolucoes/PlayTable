use super::deck::{self, Card, Deal, Shoe};
use super::{Bets, Engine, Result, Value, json};

pub(super) struct DragonTiger;

const SIDES: [&str; 2] = ["dragon", "tiger"];
const DECKS: u8 = 8;

fn deal(dragon: Card, tiger: Card) -> Deal {
    Deal::new(vec![dragon], vec![tiger], dragon.rank, tiger.rank, SIDES)
}

impl Engine for DragonTiger {
    const ID: &'static str = "dragon_tiger";
    const MAX_RETURN: u64 = 9;
    type Output = Deal;

    fn config() -> Value {
        json!({"decks": DECKS, "returns_percent": {
            "dragon": 200, "tiger": 200, "tie": 900
        }, "refund_percent": 50})
    }

    fn validate(bets: &Bets, picks: &[u8]) -> Result<()> {
        deck::validate(bets, picks, SIDES)
    }

    fn generate(_: &[u8]) -> Result<Deal> {
        let mut shoe = Shoe::new(DECKS);
        Ok(deal(shoe.draw()?, shoe.draw()?))
    }

    fn payout(bets: &Bets, outcome: &Deal) -> u64 {
        let amount = |id: &str| bets.get(id).copied().unwrap_or_default();
        if outcome.winner == "tie" {
            amount("tie") * 9 + amount("dragon") / 2 + amount("tiger") / 2
        } else {
            amount(outcome.winner) * 2
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn all_card_pairs_ignore_suit_and_refund_each_side_by_half() {
        let bets = Bets::from([
            ("dragon".into(), 10),
            ("tiger".into(), 30),
            ("tie".into(), 20),
        ]);
        let only_dragon = Bets::from([("dragon".into(), 10)]);
        DragonTiger::validate(&bets, &[]).unwrap();
        assert!(DragonTiger::validate(&bets, &[5]).is_err());
        assert!(DragonTiger::validate(&Bets::from([("player".into(), 10)]), &[]).is_err());
        let mut shoe = Shoe::new(1);
        let cards: Vec<_> = (0..52).map(|_| shoe.draw().unwrap()).collect();
        for &a in &cards {
            for &b in &cards {
                let result = deal(a, b);
                assert_eq!((result.left_score, result.right_score), (a.rank, b.rank));
                let (winner, paid, single) = if a.rank > b.rank {
                    ("dragon", 20, 20)
                } else if b.rank > a.rank {
                    ("tiger", 60, 0)
                } else {
                    ("tie", 200, 5)
                };
                assert_eq!(result.winner, winner);
                assert_eq!(DragonTiger::payout(&bets, &result), paid);
                assert_eq!(DragonTiger::payout(&only_dragon, &result), single);
            }
        }
    }
}
