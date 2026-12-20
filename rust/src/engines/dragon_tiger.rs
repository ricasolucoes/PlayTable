use super::deck::{self, Card, Deal, Shoe};
use super::{Bets, Engine, Result, Value, json};

pub(super) struct DragonTiger;

const SIDES: [&str; 2] = ["dragon", "tiger"];
const DECKS: u8 = 8;

fn deal(dragon: Card, tiger: Card) -> Deal {
    Deal::new(vec![dragon], vec![tiger], dragon.rank, tiger.rank, SIDES)
}

/// A mesa grava o par antes de liquidar a primeira carteira. O vencedor e
/// os pagamentos são sempre derivados das cartas, inclusive na recuperação.
#[derive(Clone, Copy, serde::Serialize, serde::Deserialize)]
pub struct DragonCards(Card, Card);

impl DragonCards {
    pub fn draw() -> Result<Self> {
        let mut shoe = Shoe::new(DECKS);
        Ok(Self(shoe.draw()?, shoe.draw()?))
    }

    pub fn result(self) -> Value {
        json!(deal(self.0, self.1))
    }

    pub fn winner(self) -> &'static str {
        deal(self.0, self.1).winner
    }

    pub(crate) fn settle(self, bets: &Bets) -> (Value, u64) {
        let outcome = deal(self.0, self.1);
        (json!(outcome), DragonTiger::payout_cents(bets, &outcome))
    }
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
        let DragonCards(dragon, tiger) = DragonCards::draw()?;
        Ok(deal(dragon, tiger))
    }

    fn reconstruct(_: &[u8], result: &Value) -> Result<Deal> {
        Ok(deal(
            Card::read(&result["left"][0])?,
            Card::read(&result["right"][0])?,
        ))
    }

    fn payout_cents(bets: &Bets, outcome: &Deal) -> u64 {
        let amount = |id: &str| bets.get(id).copied().unwrap_or_default();
        if outcome.winner == "tie" {
            amount("tie") * 900 + (amount("dragon") + amount("tiger")) * 50
        } else {
            amount(outcome.winner) * 200
        }
    }
}

pub(super) fn odds(stake: u64, selection: Option<&Bets>) -> Vec<super::odds::Section> {
    // Restam 31 das 32 cartas do mesmo valor. As outras se dividem
    // simetricamente entre as duas vitórias possíveis.
    let rank = u64::from(DECKS) * 4;
    super::odds::cards::<DragonTiger>(stake, selection, SIDES, [6 * rank, 6 * rank, rank - 1])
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
        let only_dragon = Bets::from([("dragon".into(), 1)]);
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
                    ("dragon", 2000, 200)
                } else if b.rank > a.rank {
                    ("tiger", 6000, 0)
                } else {
                    ("tie", 20000, 50)
                };
                assert_eq!(result.winner, winner);
                assert_eq!(DragonTiger::payout_cents(&bets, &result), paid);
                assert_eq!(DragonTiger::payout_cents(&only_dragon, &result), single);
            }
        }
    }
}
