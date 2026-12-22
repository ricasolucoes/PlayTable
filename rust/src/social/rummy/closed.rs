//! As cartas só são baixadas na batida. Cada bit identifica uma posição
//! distinta da mão, inclusive quando o segundo baralho traz uma carta igual.
use super::{Card, Game, Phase, RANKS, Rummy};
use std::cmp::Reverse;

fn valid(cards: &[Card], wild: Option<u8>) -> bool {
    let mut suits = 0u8;
    let mut ranks = 0u16;
    let mut naturals = 0;
    for &c in cards {
        if Some(c.rank()) != wild {
            naturals += 1;
            suits |= 1 << c.suit();
            ranks |= 1 << (c.rank() - 1);
        }
    }
    if cards.len() - naturals as usize > 1 {
        return false;
    }
    if ranks.count_ones() == 1 {
        return suits.count_ones() == naturals;
    }
    if suits.count_ones() != 1 || ranks.count_ones() != naturals {
        return false;
    }
    // A amplitude é o número de valores percorridos, incluindo lacunas.
    let fits = |r: u16| 16 - r.leading_zeros() - r.trailing_zeros() <= cards.len() as u32;
    fits(ranks) || (ranks & 1 != 0 && fits((ranks ^ 1) | (1 << 13)))
}

pub(super) struct Groups<'a> {
    hand: &'a [Card],
    wild: Option<u8>,
    triples: Vec<u16>,
    quads: Vec<u16>,
}

impl<'a> Groups<'a> {
    pub(super) fn new(hand: &'a [Card], wild: Option<u8>) -> Self {
        debug_assert!((9..=10).contains(&hand.len()));
        let mut this = Self {
            hand,
            wild,
            triples: vec![],
            quads: vec![],
        };
        for mask in 0u16..(1 << hand.len()) {
            let groups = match mask.count_ones() {
                3 => &mut this.triples,
                4 if hand.len() == 10 && wild.is_some() => &mut this.quads,
                _ => continue,
            };
            let mut cards = [Card(0); 4];
            let mut slots = mask;
            for c in &mut cards[..mask.count_ones() as usize] {
                *c = hand[slots.trailing_zeros() as usize];
                slots &= slots - 1;
            }
            if valid(&cards[..mask.count_ones() as usize], wild) {
                groups.push(mask);
            }
        }
        this
    }

    // Restam 6 cartas. Basta encontrar duas trincas complementares.
    fn pair(&self, rest: u16) -> Option<[u16; 2]> {
        self.triples.iter().find_map(|&a| {
            let b = rest ^ a;
            (rest & a == a && self.triples.binary_search(&b).is_ok()).then_some([a, b])
        })
    }

    pub(super) fn win(&self) -> Option<Vec<Vec<Card>>> {
        let all = (1 << self.hand.len()) - 1;
        let first = if self.hand.len() == 10 {
            &self.quads
        } else {
            &self.triples
        };
        first.iter().find_map(|&a| {
            let [b, c] = self.pair(all ^ a)?;
            Some(
                [a, b, c]
                    .into_iter()
                    .map(|mask| {
                        let mut group: Vec<_> = self
                            .hand
                            .iter()
                            .enumerate()
                            .filter_map(|(i, &card)| (mask & (1 << i) != 0).then_some(card))
                            .collect();
                        group.sort_by_key(|c| (Some(c.rank()) == self.wild, c.rank()));
                        group
                    })
                    .collect(),
            )
        })
    }

    fn coverage(&self, rest: u16) -> u8 {
        let mut count = 0;
        for &a in &self.triples {
            if rest & a != a {
                continue;
            }
            let left = rest ^ a;
            if self.pair(left).is_some() {
                return 3;
            }
            if self.triples.iter().any(|&b| b & left == b) {
                count = 2;
            } else {
                count = count.max(1);
            }
        }
        count
    }

    /// Conserva o máximo de jogos completos e, em caso de empate, as
    /// combinações de duas cartas que ainda podem virar um jogo.
    pub(super) fn discard(&self, blocked: Option<Card>) -> Card {
        let all = (1 << self.hand.len()) - 1;
        self.hand
            .iter()
            .copied()
            .enumerate()
            .filter(|(_, c)| Some(*c) != blocked)
            .max_by_key(|&(i, c)| {
                let links = if Some(c.rank()) == self.wild {
                    100
                } else {
                    self.hand
                        .iter()
                        .map(|other| {
                            if other.suit() == c.suit() {
                                match c.rank().abs_diff(other.rank()) {
                                    1 | 12 => 3,
                                    2 | 11 => 1,
                                    _ => 0,
                                }
                            } else if other.rank() == c.rank() {
                                2
                            } else {
                                0
                            }
                        })
                        .sum::<i32>()
                };
                (self.coverage(all ^ (1 << i)), Reverse(links))
            })
            .unwrap()
            .1
    }
}

impl Rummy {
    pub(super) fn closed_draw(&mut self, player: usize) {
        let Some(&top) = self.pile.last() else {
            self.draw(player, false);
            return;
        };
        let mut simulated = self.hands[player].clone();
        simulated.push(top);
        let candidate = Groups::new(&simulated, self.wild());
        // O último item é o primeiro a sair em empate. Isso impede que uma
        // mesma carta circule indefinidamente sem melhorar mão alguma.
        let open = candidate.win().is_some() || candidate.discard(None) != top;
        self.draw(player, open);
    }

    /// A carta a descartar, ou nada quando as dez já fecham.
    pub(super) fn closed_choice(&self, player: usize) -> Option<Card> {
        let hand = Groups::new(&self.hands[player], self.wild());
        if hand.win().is_some() {
            None
        } else {
            Some(hand.discard(self.blocked))
        }
    }

    pub(super) fn finish_closed(&mut self, player: usize) {
        let hand = &self.hands[player];
        if let Some(groups) = Groups::new(hand, self.wild()).win() {
            self.winning_groups = groups;
            let points = if hand.len() == 10 { 2 } else { 1 };
            self.scores[player] += points;
            self.result = format!("{{{player}}} bateu com {} cartas!", hand.len());
            self.winner = Some(player);
        } else if self.deck.is_empty() {
            self.result = "Monte esgotado • Mão empatada.".to_owned();
        } else {
            return;
        }
        self.blocked = None;
        self.phase = if self.game == Game::Pife || self.scores[player] >= 3 {
            Phase::Over
        } else {
            Phase::Between
        };
    }

    pub(super) fn closed_score(&self, me: usize) -> String {
        let seats = self.crew.around(me);
        if let Some(vira) = self.vira {
            let tally: Vec<_> = seats
                .map(|s| format!("{} {}", self.crew.name(s, me), self.scores[s]))
                .collect();
            format!(
                "{}\nVira {} • Curinga {}",
                tally.join(" • "),
                vira.face(),
                RANKS[(vira.rank() % 13) as usize]
            )
        } else {
            let names: Vec<_> = seats.map(|s| self.crew.name(s, me)).collect();
            format!("{}   |   3 jogos de 3", names.join(" • "))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::tests::touch;
    use super::super::Crew;
    use super::*;

    #[test]
    fn groups_reject_duplicate_suits_wraparound_and_excess_wilds() {
        assert!(valid(&[Card(11), Card(12), Card(0)], None));
        assert!(valid(&[Card(0), Card(1), Card(2)], None));
        assert!(valid(&[Card(4), Card(17), Card(30)], None));
        assert!(!valid(&[Card(4), Card(17), Card(56)], None));
        assert!(!valid(&[Card(12), Card(0), Card(1)], None));
        assert!(!valid(&[Card(0), Card(13), Card(28)], Some(1)));
        assert!(valid(&[Card(0), Card(3), Card(5)], Some(1)));
    }

    #[test]
    fn choosing_disjoint_melds_requires_backtracking() {
        // A♣, A♦, A♥ formam uma trinca, mas só a partição em sequências fecha.
        let hand = [0, 13, 26, 1, 2, 14, 15, 37, 38].map(Card);
        let groups = Groups::new(&hand, None).win().unwrap();
        assert_eq!(groups.len(), 3);
        assert!(groups.iter().all(|g| g[0].suit() == g[1].suit()));
        assert!(
            hand.iter()
                .all(|c| groups.iter().flatten().filter(|&d| d == c).count() == 1)
        );
    }

    #[test]
    fn cacheta_wraps_vira_and_ten_counts_double_then_nine_wins() {
        let mut g = Rummy::new("cacheta", Crew::solo(4));
        g.hands[0] = [2, 3, 4, 5, 15, 16, 17, 28, 29, 30].map(Card).to_vec();
        g.phase = Phase::Play;
        g.turn = 0;
        g.vira = Some(Card(12));
        assert_eq!(g.wild(), Some(1));
        assert!(touch(&mut g, "finish"));
        assert_eq!(g.scores, [2, 0, 0, 0]);
        assert_eq!(g.phase, Phase::Between);
        assert!(touch(&mut g, "next"));
        g.phase = Phase::Play;
        g.turn = 0;
        g.hands[0] = [2, 3, 4, 5, 15, 16, 17, 28, 29, 30].map(Card).to_vec();
        g.vira = Some(Card(12));
        g.blocked = None;
        assert!(touch(&mut g, "card:5"));
        assert!(touch(&mut g, "discard"));
        assert_eq!(g.scores[0], 3);
        assert_eq!(g.phase, Phase::Over);
    }

    #[test]
    fn pife_requires_nine_and_keeps_physical_twins_separate() {
        let mut g = Rummy::new("pife", Crew::solo(4));
        g.hands[0] = [2, 3, 4, 54, 55, 56, 28, 29, 30, 5].map(Card).to_vec();
        g.phase = Phase::Play;
        g.turn = 0;
        assert!(!touch(&mut g, "finish"));
        assert!(touch(&mut g, "card:5"));
        assert!(touch(&mut g, "discard"));
        assert_eq!(g.phase, Phase::Over);
        assert_eq!(g.winning_groups.len(), 3);
    }
}
