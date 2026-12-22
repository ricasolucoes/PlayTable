//! Quem senta em cada cadeira. A regra pergunta só se a cadeira é da máquina;
//! os nomes existem para as frases, que mudam conforme quem lê.
const CAST: [&str; 5] = ["Yumi", "Léo", "Clara", "Raul", "Nina"];

pub struct Crew {
    names: Vec<String>,
    bots: Vec<bool>,
}

impl Crew {
    /// Uma pessoa na cadeira 0 e a máquina no resto.
    pub fn solo(seats: usize) -> Self {
        Self::table(vec![String::new()], seats)
    }

    /// As pessoas nas primeiras cadeiras, na ordem da sala.
    pub fn table(people: Vec<String>, seats: usize) -> Self {
        let mut names = people;
        let humans = names.len();
        let free = CAST.iter().filter(|c| !names.iter().any(|n| n == *c));
        let fill: Vec<String> = free
            .take(seats.saturating_sub(humans))
            .map(|c| (*c).to_owned())
            .collect();
        names.extend(fill);
        let bots = (0..names.len()).map(|i| i >= humans).collect();
        Self { names, bots }
    }

    pub fn len(&self) -> usize {
        self.names.len()
    }

    pub fn bot(&self, seat: usize) -> bool {
        self.bots[seat]
    }

    pub fn leave(&mut self, seat: usize) {
        self.bots[seat] = true;
    }

    /// A primeira pessoa que ainda está na mesa.
    pub fn lead(&self) -> usize {
        self.bots.iter().position(|b| !b).unwrap_or(0)
    }

    pub fn name(&self, seat: usize, me: usize) -> &str {
        if seat == me { "Você" } else { &self.names[seat] }
    }

    /// Os nomes a partir de quem lê: o índice 0 é sempre você.
    pub fn names(&self, me: usize) -> Vec<&str> {
        self.around(me).map(|seat| self.name(seat, me)).collect()
    }

    /// As cadeiras na ordem em que `me` as vê em volta da mesa.
    pub fn around(&self, me: usize) -> impl Iterator<Item = usize> + use<> {
        let seats = self.len();
        (0..seats).map(move |i| (me + i) % seats)
    }

    /// Lugar de `seat` visto por `me`.
    pub fn from(&self, seat: usize, me: usize) -> usize {
        (seat + self.len() - me) % self.len()
    }

    /// Troca cada `{n}` pelo nome da cadeira n, do ponto de vista de `me`.
    pub fn fill(&self, phrase: &str, me: usize) -> String {
        (0..self.len()).fold(phrase.to_owned(), |text, seat| {
            text.replace(&format!("{{{seat}}}"), self.name(seat, me))
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_reader_is_the_first_seat() {
        let crew = Crew::table(vec!["Ana".into(), "Léo".into()], 4);
        assert_eq!(crew.names(0), ["Você", "Léo", "Yumi", "Clara"]);
        assert_eq!(crew.names(1), ["Você", "Yumi", "Clara", "Ana"]);
        assert_eq!(crew.fill("{0} pediu a {1}", 1), "Ana pediu a Você");
        assert_eq!((crew.from(0, 1), crew.from(1, 1)), (3, 0));
        assert!(!crew.bot(1) && crew.bot(2));
    }
}
