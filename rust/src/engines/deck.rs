//! Sapata nova por rodada. No sorteio parcial de Fisher–Yates, cada retirada
//! escolhe um índice uniforme e exclui a carta física do próximo sorteio.
use super::{Bets, Error, Result, random_index};
use serde::Serialize;

#[derive(Clone, Copy, Debug, Serialize, serde::Deserialize)]
pub(super) struct Card {
    pub rank: u8,
    pub suit: char,
}

impl Card {
    pub fn read(value: &serde_json::Value) -> Result<Self> {
        let card: Self = serde::Deserialize::deserialize(value).map_err(|_| Error::Invalid)?;
        if !(1..=13).contains(&card.rank) || !matches!(card.suit, 'S' | 'H' | 'D' | 'C') {
            return Err(Error::Invalid);
        }
        Ok(card)
    }
}

pub(super) struct Shoe(Vec<Card>);

impl Shoe {
    pub fn new(decks: u8) -> Self {
        let mut cards = Vec::with_capacity(usize::from(decks) * 52);
        for _ in 0..decks {
            for suit in ['S', 'H', 'D', 'C'] {
                for rank in 1..=13 {
                    cards.push(Card { rank, suit });
                }
            }
        }
        Self(cards)
    }

    pub fn draw(&mut self) -> Result<Card> {
        let index = random_index(self.0.len())?;
        Ok(self.0.swap_remove(index))
    }
}

#[derive(Debug, Serialize)]
pub(super) struct Deal {
    pub left: Vec<Card>,
    pub right: Vec<Card>,
    pub left_score: u8,
    pub right_score: u8,
    pub winner: &'static str,
}

impl Deal {
    pub fn new(
        left: Vec<Card>,
        right: Vec<Card>,
        left_score: u8,
        right_score: u8,
        sides: [&'static str; 2],
    ) -> Self {
        let winner = match left_score.cmp(&right_score) {
            std::cmp::Ordering::Greater => sides[0],
            std::cmp::Ordering::Less => sides[1],
            std::cmp::Ordering::Equal => "tie",
        };
        Self {
            left,
            right,
            left_score,
            right_score,
            winner,
        }
    }
}

pub(super) fn validate(bets: &Bets, picks: &[u8], sides: [&str; 2]) -> Result<()> {
    if !picks.is_empty()
        || bets
            .keys()
            .any(|id| id != "tie" && !sides.contains(&id.as_str()))
    {
        return Err(Error::Invalid);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeMap;

    #[test]
    fn every_physical_card_is_drawn_exactly_once() {
        for n in [1, 2, 8] {
            let mut shoe = Shoe::new(n);
            let mut counts = BTreeMap::new();
            for remaining in (0..usize::from(n) * 52).rev() {
                let c = shoe.draw().unwrap();
                assert!((1..=13).contains(&c.rank));
                assert!(matches!(c.suit, 'S' | 'H' | 'D' | 'C'));
                *counts.entry((c.rank, c.suit)).or_insert(0) += 1;
                assert_eq!(shoe.0.len(), remaining);
            }
            assert_eq!(counts.len(), 52);
            assert!(counts.values().all(|count| *count == n));
            assert!(shoe.draw().is_err());
        }
    }
}
