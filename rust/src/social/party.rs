//! Jogos sem fichas. Cada turno publica só as informações que a tela pode mostrar.
use super::{random, shuffle};
use serde_json::{Value, json};

mod stop;
#[cfg(test)]
mod tests;

pub struct Party(Game);

enum Game {
    Ace(Ace),
    Sticks(Sticks),
    Duel(Duel),
    Stop(stop::Stop),
}

impl Party {
    pub fn new(game: &str) -> Self {
        Self(match game {
            "onde_esta_as" => Game::Ace(Ace::round(1, 0, 0)),
            "purrinha" => Game::Sticks(Sticks::default()),
            "batalha_dados" => Game::Duel(Duel::new()),
            "stop" => Game::Stop(stop::Stop::default()),
            _ => unreachable!("jogo fora do catálogo"),
        })
    }

    pub fn view(&self) -> Value {
        match &self.0 {
            Game::Ace(g) => g.view(),
            Game::Sticks(g) => g.view(),
            Game::Duel(g) => g.view(),
            Game::Stop(g) => g.view(),
        }
    }

    pub fn act(&mut self, action: &str) -> bool {
        let (verb, arg) = action.split_once('/').unwrap_or((action, ""));
        let n = arg.parse::<usize>().unwrap_or(usize::MAX);
        match &mut self.0 {
            Game::Ace(g) => g.act(verb, n),
            Game::Sticks(g) => g.act(verb, n),
            Game::Duel(g) => g.act(verb, n),
            Game::Stop(g) => g.act(verb, arg, n),
        }
    }
}

struct Ace {
    round: usize,
    hits: usize,
    streak: usize,
    start: [usize; 3],
    swaps: Vec<[usize; 2]>,
    pick: Option<usize>,
}

impl Ace {
    fn round(round: usize, hits: usize, streak: usize) -> Self {
        let mut start = [0, 1, 2];
        shuffle(&mut start);
        let mut swaps = Vec::new();
        let pairs = [[0, 1], [0, 2], [1, 2]];
        let mut idx = random(3);
        for _ in 0..(round + 3) {
            swaps.push(pairs[idx]);
            idx = (idx + 1 + random(2)) % 3;
        }
        Self {
            round,
            hits,
            streak,
            start,
            swaps,
            pick: None,
        }
    }

    fn order(&self) -> [usize; 3] {
        let mut order = self.start;
        for &[a, b] in &self.swaps {
            order.swap(a, b);
        }
        order
    }

    fn view(&self) -> Value {
        json!({
            "round":self.round, "hits":self.hits, "streak":self.streak,
            "start":self.start, "swaps":self.swaps, "pick":self.pick,
            "order":self.pick.map(|_| self.order()), "finished": self.round == 5 && self.pick.is_some(),
        })
    }

    fn act(&mut self, verb: &str, n: usize) -> bool {
        match verb {
            "choose" if self.pick.is_none() && n < 3 => {
                self.pick = Some(n);
                if self.order()[n] == 0 {
                    self.hits += 1;
                    self.streak += 1;
                } else {
                    self.streak = 0;
                }
            }
            "next" if self.pick.is_some() && self.round < 5 => {
                *self = Self::round(self.round + 1, self.hits, self.streak);
            }
            _ => return false,
        }
        true
    }
}

struct Sticks {
    round: usize,
    left: [usize; 3],
    hidden: [Option<usize>; 3],
    guesses: [Option<usize>; 3],
}

impl Default for Sticks {
    fn default() -> Self {
        Self {
            round: 1,
            left: [3; 3],
            hidden: [None; 3],
            guesses: [None; 3],
        }
    }
}

impl Sticks {
    fn total(&self) -> usize {
        self.hidden.iter().flatten().sum()
    }

    fn revealed(&self) -> bool {
        self.guesses.iter().all(Option::is_some)
    }

    fn view(&self) -> Value {
        let revealed = self.revealed();
        json!({
            "round":self.round, "left":self.left, "own":self.hidden[0], "guesses":self.guesses,
            "first":(self.round - 1) % 3, "revealed":revealed, "finished":self.left.contains(&0),
            "hidden":revealed.then_some(self.hidden), "total":revealed.then(|| self.total()),
            "winner":revealed.then(|| self.guesses.iter().position(|n| *n == Some(self.total()))),
        })
    }

    fn act(&mut self, verb: &str, n: usize) -> bool {
        let max = self.left.iter().sum::<usize>();
        match verb {
            "hide" if self.hidden[0].is_none() && n <= self.left[0] => {
                self.hidden = [
                    Some(n),
                    Some(random(self.left[1] + 1)),
                    Some(random(self.left[2] + 1)),
                ];
            }
            "guess"
                if self.hidden[0].is_some()
                    && self.guesses[0].is_none()
                    && n <= max
                    && !self.guesses.contains(&Some(n)) =>
            {
                self.guesses[0] = Some(n);
            }
            "next" if self.revealed() && !self.left.contains(&0) => {
                self.round += 1;
                self.hidden = [None; 3];
                self.guesses = [None; 3];
                return true;
            }
            _ => return false,
        }
        // A ordem de fala muda a cada rodada. O bot vê apenas o próprio punho.
        for step in 0..3 {
            let i = (self.round - 1 + step) % 3;
            if self.guesses[i].is_some() {
                continue;
            }
            if i == 0 {
                return true;
            }
            let own = self.hidden[i].unwrap();
            let mut options: Vec<_> = (own..=own + max - self.left[i])
                .filter(|v| !self.guesses.contains(&Some(*v)))
                .collect();
            shuffle(&mut options);
            self.guesses[i] = options.first().copied();
        }
        if let Some(i) = self.guesses.iter().position(|n| *n == Some(self.total())) {
            self.left[i] -= 1;
        }
        true
    }
}

/// Seis faces para seis rodadas. Os rivais escolhem antes de aceitar a
/// entrada humana. A maior face que ninguém repetiu pontua sozinha.
struct Duel {
    available: [Vec<usize>; 3],
    score: [usize; 3],
    dice: [usize; 2],
    picks: [usize; 3],
}

impl Duel {
    fn new() -> Self {
        let mut duel = Self {
            available: std::array::from_fn(|_| (1..=6).collect()),
            score: [0; 3],
            dice: [0; 2],
            picks: [0; 3],
        };
        duel.roll();
        duel
    }

    fn roll(&mut self) {
        self.dice = [random(6) + 1, random(6) + 1];
        self.picks[0] = 0;
        for i in 1..=2 {
            let hand = &self.available[i];
            // Um oponente tende a guardar os números maiores, o outro arrisca.
            let index = if i == 1 && random(3) != 0 {
                (self.dice.iter().sum::<usize>() - 2) * (hand.len() - 1) / 10
            } else {
                random(hand.len())
            };
            self.picks[i] = hand[index];
        }
    }

    fn winner(&self) -> Option<usize> {
        (0..3)
            .filter(|&i| self.picks.iter().filter(|&&v| v == self.picks[i]).count() == 1)
            .max_by_key(|&i| self.picks[i])
    }

    fn view(&self) -> Value {
        let revealed = self.picks[0] > 0;
        json!({
            "round":7 - self.available[0].len() - usize::from(revealed),
            "dice":self.dice, "points": self.dice.iter().sum::<usize>(), "score":self.score,
            "picks":revealed.then_some(self.picks), "winner":revealed.then(|| self.winner()),
            "available":self.available, "finished":self.available[0].is_empty(),
        })
    }

    fn act(&mut self, verb: &str, n: usize) -> bool {
        match verb {
            "choose" if self.picks[0] == 0 && self.available[0].contains(&n) => {
                self.picks[0] = n;
                for (hand, face) in self.available.iter_mut().zip(self.picks) {
                    hand.retain(|v| *v != face);
                }
                if let Some(i) = self.winner() {
                    self.score[i] += self.dice.iter().sum::<usize>();
                }
            }
            "next" if self.picks[0] > 0 && !self.available[0].is_empty() => self.roll(),
            _ => return false,
        }
        true
    }
}
