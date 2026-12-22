//! A mesma partida alimenta a mesa online e o treino com adversários locais.
//! A única saída pública de dados é a visão individual de um assento.
use super::{Crew, Match};
use serde_json::{Value, json};

pub const CAPACITY: usize = 6;

pub struct Game {
    hands: Vec<Vec<u8>>,
    turn: usize,
    round: u32,
    bid: Option<(usize, u8, usize)>,
    result: Option<(usize, usize)>, // perdedor e quantidade conferida
}

impl Game {
    pub fn new(count: usize) -> Self {
        assert!((2..=CAPACITY).contains(&count));
        let mut game = Self {
            hands: vec![vec![0; 5]; count],
            turn: 0,
            round: 0,
            bid: None,
            result: None,
        };
        game.roll();
        game
    }

    fn roll(&mut self) {
        self.round += 1;
        self.bid = None;
        self.result = None;
        for d in self.hands.iter_mut().flatten() {
            *d = super::random(6) as u8 + 1;
        }
    }

    fn total(&self) -> usize {
        self.hands.iter().map(Vec::len).sum()
    }

    fn next(&self, seat: usize) -> usize {
        let mut i = (seat + 1) % self.hands.len();
        while self.hands[i].is_empty() {
            i = (i + 1) % self.hands.len();
        }
        i
    }

    pub fn turn(&self) -> usize {
        self.turn
    }

    pub fn revealed(&self) -> bool {
        self.result.is_some()
    }

    pub fn over(&self) -> bool {
        self.result.is_some_and(|(seat, _)| {
            self.hands[seat].len() == 1 && self.hands.iter().filter(|h| !h.is_empty()).count() == 2
        })
    }

    pub fn act(&mut self, seat: usize, action: &str) -> bool {
        if self.turn != seat || self.revealed() {
            return false;
        }
        if action == "doubt" {
            let Some((quantity, face, by)) = self.bid else {
                return false;
            };
            let count = self.hands.iter().flatten().filter(|&&d| d == face).count();
            self.result = Some((if count >= quantity { seat } else { by }, count));
            return true;
        }
        let Some((n, f)) = action.strip_prefix("bid/").and_then(|s| s.split_once('/')) else {
            return false;
        };
        let (Ok(n), Ok(f)) = (n.parse::<usize>(), f.parse::<u8>()) else {
            return false;
        };
        if !(1..=self.total()).contains(&n)
            || !(1..=6).contains(&f)
            || self.bid.is_some_and(|(q, v, _)| (n, f) <= (q, v))
        {
            return false;
        }
        self.bid = Some((n, f, seat));
        self.turn = self.next(seat);
        true
    }

    // O bot conhece apenas seu copo, a quantidade total e a declaração pública.
    pub fn advance(&mut self) -> bool {
        if self.over() {
            return false;
        }
        if let Some((lost, _)) = self.result {
            self.hands[lost].pop();
            self.turn = if self.hands[lost].is_empty() {
                self.next(lost)
            } else {
                lost
            };
            self.roll();
            return true;
        }
        let hand = &self.hands[self.turn];
        let count = |face| hand.iter().filter(|&&d| d == face).count();
        let face = (1..=6).max_by_key(|&f| count(f)).unwrap();
        let quantity = if let Some((n, f, _)) = self.bid {
            let estimate = count(f) + (self.total() - hand.len() + 3) / 6;
            if n > estimate + super::random(2) || (n == self.total() && face <= f) {
                return self.act(self.turn, "doubt");
            }
            n + usize::from(face <= f)
        } else {
            count(face).max(1)
        };
        self.act(self.turn, &format!("bid/{quantity}/{face}"))
    }

    pub fn view(&self, seat: usize) -> Value {
        let hands: Vec<_> = self
            .hands
            .iter()
            .enumerate()
            .map(|(i, hand)| {
                let mut public = json!({"count": hand.len()});
                if i == seat || self.revealed() {
                    public["dice"] = json!(hand);
                }
                public
            })
            .collect();
        let winner = self
            .result
            .filter(|_| self.over())
            .map(|(lost, _)| self.next(lost));
        json!({
            "me": seat, "turn": self.turn, "round": self.round, "hands": hands,
            "bid": self.bid, "result": self.result, "over": self.over(), "winner": winner
        })
    }
}

/// A partida fora do servidor das mesas: contra a máquina ou numa sala. Aqui os
/// lugares não giram; `me` diz qual deles é o de quem lê.
pub(super) struct Local {
    game: Game,
    crew: Crew,
}

impl Local {
    pub(super) fn new(crew: Crew) -> Self {
        Self {
            game: Game::new(crew.len()),
            crew,
        }
    }
}

impl Match for Local {
    fn act(&mut self, seat: usize, action: &str) -> bool {
        if seat >= self.crew.len() || self.crew.bot(seat) {
            return false;
        }
        match action {
            "next" if self.game.revealed() => self.game.advance(),
            // Quem tem a máquina na vez pede que ela jogue, no ritmo da tela.
            "bot" if !self.game.revealed() && self.crew.bot(self.game.turn()) => {
                self.game.advance()
            }
            _ => self.game.act(seat, action),
        }
    }

    fn vacate(&mut self, seat: usize) {
        self.crew.leave(seat);
    }

    fn view(&self, me: usize) -> Value {
        let mut view = self.game.view(me);
        let seats = 0..self.crew.len();
        view["names"] = seats.clone().map(|s| self.crew.name(s, me)).collect();
        view["bots"] = seats.map(|s| self.crew.bot(s)).collect();
        let won = view["winner"] == me;
        super::verdict(&mut view, self.game.over(), won, false);
        view
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn challenge_is_private_until_reveal_and_exact_count_wins() {
        let mut g = Game::new(3);
        g.hands = vec![vec![2, 3], vec![3], vec![1]];
        for bad in ["doubt", "bid/5/1", "bid/0/1", "bid/1/7", "bid/1/0", "bot"] {
            assert!(!g.act(0, bad));
        }
        assert!(!g.act(2, "bid/1/3"));
        assert!(g.act(0, "bid/2/3"));
        assert!(!g.act(1, "bid/2/3"));
        assert!(!g.act(1, "bid/2/2"));
        assert!(g.view(1)["hands"][0].get("dice").is_none());
        assert!(g.act(1, "doubt"));
        assert_eq!(g.view(1)["hands"][0]["dice"], json!([2, 3]));
        assert_eq!(g.result, Some((1, 2)));
        assert!(!g.act(1, "doubt"));
        assert!(g.advance());
        assert_eq!(g.turn(), 2);
        assert!(g.hands[1].is_empty());
        assert!(g.act(2, "bid/3/5"));
        g.hands[0][0] = 6;
        assert!(g.act(0, "doubt"));
        assert_eq!(g.view(2)["winner"], 0);
        assert!(!g.advance());
    }

    #[test]
    fn simulation_always_ends_with_one_winner() {
        for n in 2..=CAPACITY {
            let mut g = Game::new(n);
            for _ in 0..6000 {
                if !g.advance() {
                    break;
                }
            }
            assert!(g.over());
            assert!(g.view(0)["winner"].is_number());
        }
    }
}
