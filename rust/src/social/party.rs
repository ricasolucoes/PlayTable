//! Jogos sem fichas. Cada pessoa recebe só o que a tela dela pode mostrar.
use super::{Crew, Match, random, shuffle, verdict};
use serde_json::{Value, json};

mod stop;
#[cfg(test)]
mod tests;

pub(super) fn table(game: &str, crew: Crew) -> Box<dyn Match> {
    match game {
        "onde_esta_as" => Box::new(Ace::round(1, 0, 0)),
        "purrinha" => Box::new(Sticks::new(crew)),
        "batalha_dados" => Box::new(Duel::new(crew)),
        _ => unreachable!("jogo fora do catálogo"),
    }
}

pub(super) fn stop(people: Option<Vec<String>>) -> Box<dyn Match> {
    Box::new(people.map_or_else(stop::Stop::default, stop::Stop::apart))
}

/// `verbo/número`. Sem número válido devolve um valor que nenhuma regra aceita.
fn split(action: &str) -> (&str, usize) {
    let (verb, arg) = action.split_once('/').unwrap_or((action, ""));
    (verb, arg.parse().unwrap_or(usize::MAX))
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

}

impl Match for Ace {
    fn view(&self, me: usize) -> Value {
        let over = self.round == 5 && self.pick.is_some();
        let mut view = json!({
            "names": Crew::solo(1).names(me), "round":self.round, "hits":self.hits, "streak":self.streak,
            "start":self.start, "swaps":self.swaps, "pick":self.pick,
            "order":self.pick.map(|_| self.order()), "finished": over,
        });
        // Três acertos em cinco é mais do que a sorte entrega.
        verdict(&mut view, over, self.hits >= 3, false);
        view
    }

    fn vacate(&mut self, _seat: usize) {}

    fn act(&mut self, _seat: usize, action: &str) -> bool {
        let (verb, n) = split(action);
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

/// Purrinha. Todos escondem ao mesmo tempo e depois falam um de cada vez.
struct Sticks {
    crew: Crew,
    round: usize,
    left: Vec<usize>,
    hidden: Vec<Option<usize>>,
    guesses: Vec<Option<usize>>,
}

impl Sticks {
    fn new(crew: Crew) -> Self {
        let seats = crew.len();
        Self {
            crew,
            round: 1,
            left: vec![3; seats],
            hidden: vec![None; seats],
            guesses: vec![None; seats],
        }
    }

    fn total(&self) -> usize {
        self.hidden.iter().flatten().sum()
    }

    fn revealed(&self) -> bool {
        self.guesses.iter().all(Option::is_some)
    }

    fn over(&self) -> bool {
        self.left.contains(&0)
    }

    fn winner(&self) -> Option<usize> {
        self.guesses
            .iter()
            .position(|n| *n == Some(self.total()))
            .filter(|_| self.revealed())
    }

    fn first(&self) -> usize {
        (self.round - 1) % self.crew.len()
    }

    /// Quem fala agora. Nulo enquanto alguém ainda esconde e depois da revelação.
    fn turn(&self) -> Option<usize> {
        let seats = self.crew.len();
        (0..seats)
            .map(|step| (self.first() + step) % seats)
            .find(|&i| self.guesses[i].is_none())
            .filter(|_| self.hidden.iter().all(Option::is_some))
    }

    /// A máquina esconde só depois das pessoas, e fala conhecendo apenas o
    /// próprio punho.
    fn bots(&mut self) {
        let seats = self.crew.len();
        if (0..seats).any(|i| !self.crew.bot(i) && self.hidden[i].is_none()) {
            return;
        }
        for i in 0..seats {
            if self.hidden[i].is_none() {
                self.hidden[i] = Some(random(self.left[i] + 1));
            }
        }
        let max = self.left.iter().sum::<usize>();
        while let Some(i) = self.turn() {
            if !self.crew.bot(i) {
                return;
            }
            let own = self.hidden[i].unwrap();
            let mut options: Vec<_> = (own..=own + max - self.left[i])
                .filter(|v| !self.guesses.contains(&Some(*v)))
                .collect();
            shuffle(&mut options);
            self.guess(i, options.first().copied().unwrap_or(own));
        }
    }

    fn guess(&mut self, seat: usize, n: usize) {
        self.guesses[seat] = Some(n);
        if let Some(i) = self.winner() {
            self.left[i] -= 1;
        }
    }
}

impl Match for Sticks {
    fn view(&self, me: usize) -> Value {
        let revealed = self.revealed();
        let from = |seat: usize| self.crew.from(seat, me);
        let around = |all: &[Option<usize>]| -> Vec<Option<usize>> {
            self.crew.around(me).map(|i| all[i]).collect()
        };
        let left: Vec<_> = self.crew.around(me).map(|i| self.left[i]).collect();
        let ready: Vec<_> = self
            .crew
            .around(me)
            .map(|i| self.hidden[i].is_some())
            .collect();
        let mut view = json!({
            "names": self.crew.names(me), "round": self.round, "left": left,
            "own": self.hidden[me], "ready": ready, "guesses": around(&self.guesses),
            "first": from(self.first()), "turn": self.turn().map(from),
            "revealed": revealed, "finished": self.over(),
            "hidden": revealed.then(|| around(&self.hidden)),
            "total": revealed.then(|| self.total()),
            "winner": revealed.then(|| self.winner().map(from)),
        });
        verdict(&mut view, self.over(), self.left[me] == 0, false);
        view
    }

    fn act(&mut self, seat: usize, action: &str) -> bool {
        let (verb, n) = split(action);
        if seat >= self.crew.len() || self.crew.bot(seat) {
            return false;
        }
        let max = self.left.iter().sum::<usize>();
        match verb {
            "hide" if self.hidden[seat].is_none() && n <= self.left[seat] => {
                self.hidden[seat] = Some(n);
            }
            "guess"
                if self.turn() == Some(seat) && n <= max && !self.guesses.contains(&Some(n)) =>
            {
                self.guess(seat, n);
            }
            "next" if self.revealed() && !self.over() => {
                self.round += 1;
                self.hidden.fill(None);
                self.guesses.fill(None);
                return true;
            }
            _ => return false,
        }
        self.bots();
        true
    }

    fn vacate(&mut self, seat: usize) {
        self.crew.leave(seat);
        if !self.revealed() {
            self.bots();
        }
    }
}

/// Seis faces para seis rodadas. Todos escolhem ao mesmo tempo, e as escolhas
/// só aparecem juntas. A maior face que ninguém repetiu pontua sozinha.
struct Duel {
    crew: Crew,
    available: Vec<Vec<usize>>,
    score: Vec<usize>,
    dice: [usize; 2],
    picks: Vec<Option<usize>>,
}

impl Duel {
    fn new(crew: Crew) -> Self {
        let seats = crew.len();
        let mut duel = Self {
            crew,
            available: vec![(1..=6).collect(); seats],
            score: vec![0; seats],
            dice: [0; 2],
            picks: vec![None; seats],
        };
        duel.roll();
        duel
    }

    fn roll(&mut self) {
        self.dice = [random(6) + 1, random(6) + 1];
        self.picks.fill(None);
        // A máquina escolhe antes de qualquer pessoa.
        for i in 0..self.crew.len() {
            if self.crew.bot(i) {
                self.bot_pick(i);
            }
        }
    }

    fn bot_pick(&mut self, i: usize) {
        let hand = &self.available[i];
        // Um oponente tende a guardar os números maiores, o outro arrisca.
        let index = if i % 2 == 1 && random(3) != 0 {
            (self.dice.iter().sum::<usize>() - 2) * (hand.len() - 1) / 10
        } else {
            random(hand.len())
        };
        self.picks[i] = Some(hand[index]);
    }

    fn revealed(&self) -> bool {
        self.picks.iter().all(Option::is_some)
    }

    fn over(&self) -> bool {
        self.available[0].is_empty()
    }

    fn winner(&self) -> Option<usize> {
        (0..self.picks.len())
            .filter(|&i| self.picks.iter().filter(|&&v| v == self.picks[i]).count() == 1)
            .max_by_key(|&i| self.picks[i])
    }

    fn settle(&mut self) {
        if !self.revealed() {
            return;
        }
        for (hand, face) in self.available.iter_mut().zip(&self.picks) {
            hand.retain(|v| Some(*v) != *face);
        }
        if let Some(i) = self.winner() {
            self.score[i] += self.dice.iter().sum::<usize>();
        }
    }
}

impl Match for Duel {
    fn view(&self, me: usize) -> Value {
        let revealed = self.revealed();
        let around = || self.crew.around(me);
        let ready: Vec<_> = around().map(|i| self.picks[i].is_some()).collect();
        let mut view = json!({
            "names": self.crew.names(me),
            "round":7 - self.available[0].len() - usize::from(revealed),
            "dice":self.dice, "points": self.dice.iter().sum::<usize>(),
            "score": around().map(|i| self.score[i]).collect::<Vec<_>>(),
            "pick": self.picks[me], "ready": ready,
            "picks": revealed.then(|| around().map(|i| self.picks[i]).collect::<Vec<_>>()),
            "winner": revealed.then(|| self.winner().map(|i| self.crew.from(i, me))),
            "available": around().map(|i| &self.available[i]).collect::<Vec<_>>(),
            "finished":self.over(),
        });
        let best = *self.score.iter().max().unwrap();
        let won = self.score[me] == best;
        let tied = self.score.iter().filter(|&&s| s == best).count() > 1;
        verdict(&mut view, self.over(), won, won && tied);
        view
    }

    fn act(&mut self, seat: usize, action: &str) -> bool {
        let (verb, n) = split(action);
        if seat >= self.crew.len() || self.crew.bot(seat) {
            return false;
        }
        match verb {
            "choose" if self.picks[seat].is_none() && self.available[seat].contains(&n) => {
                self.picks[seat] = Some(n);
                self.settle();
            }
            "next" if self.revealed() && !self.over() => self.roll(),
            _ => return false,
        }
        true
    }

    fn vacate(&mut self, seat: usize) {
        self.crew.leave(seat);
        if self.picks[seat].is_none() {
            self.bot_pick(seat);
            self.settle();
        }
    }
}
