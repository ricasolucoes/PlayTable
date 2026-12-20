//! Partidas locais por pontos. A interface recebe só as cartas visíveis.
use super::shuffle;
use serde_json::{Value, json};

mod forecast;
mod seven;
mod truco;

pub struct Tricks(Game);

enum Game {
    Truco(truco::Truco),
    Forecast(forecast::Forecast),
    Seven(seven::Seven),
}

impl Tricks {
    pub fn new(game: &str) -> Self {
        Self(match game {
            "truco_paulista" => Game::Truco(truco::Truco::new(false)),
            "truco_mineiro" => Game::Truco(truco::Truco::new(true)),
            "fodinha" => Game::Forecast(forecast::Forecast::new()),
            "sete_e_meio" => Game::Seven(seven::Seven::new()),
            _ => unreachable!("modalidade de cartas desconhecida"),
        })
    }

    pub fn view(&self) -> Value {
        match &self.0 {
            Game::Truco(t) => t.view(),
            Game::Forecast(f) => f.view(),
            Game::Seven(s) => s.view(),
        }
    }

    pub fn act(&mut self, action: &str) -> bool {
        match &mut self.0 {
            Game::Truco(t) => t.act(action),
            Game::Forecast(f) => f.act(action),
            Game::Seven(s) => s.act(action),
        }
    }
}

const NAMES: [&str; 4] = ["Você", "Bia", "Caio", "Duda"];
const RANKS: [u8; 10] = [4, 5, 6, 7, 12, 11, 13, 1, 2, 3];
const SUITS: [char; 4] = ['♦', '♠', '♥', '♣'];

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
struct Card(u8, char);

fn rank_label(rank: u8) -> &'static str {
    match rank {
        1 => "A",
        2 => "2",
        3 => "3",
        4 => "4",
        5 => "5",
        6 => "6",
        7 => "7",
        11 => "J",
        12 => "Q",
        13 => "K",
        _ => unreachable!(),
    }
}

impl Card {
    fn face(self) -> String {
        format!("{}{}", rank_label(self.0), self.1)
    }

    fn index(self) -> usize {
        RANKS.iter().position(|&n| n == self.0).unwrap()
    }

    fn trump(self) -> u8 {
        RANKS[(self.index() + 1) % RANKS.len()]
    }

    /// Uma manilha sempre supera qualquer uma das dez forças comuns.
    fn strength(self, vira: Option<Card>) -> usize {
        match vira {
            Some(c) if self.0 == c.trump() => 10 + SUITS.iter().position(|&s| s == self.1).unwrap(),
            None => match self {
                Card(4, '♣') => 13,
                Card(7, '♥') => 12,
                Card(1, '♠') => 11,
                Card(7, '♦') => 10,
                _ => self.index(),
            },
            _ => self.index(),
        }
    }
}

fn deck() -> Vec<Card> {
    let mut cards: Vec<_> = RANKS
        .into_iter()
        .flat_map(|rank| SUITS.map(|suit| Card(rank, suit)))
        .collect();
    shuffle(&mut cards);
    cards
}

fn display_cards(cards: &[Card], playable: bool, blind: bool) -> Vec<Value> {
    cards
        .iter()
        .enumerate()
        .map(|(i, card)| {
            let mut data = json!({"face": if blind { "?".to_owned() } else { card.face() }});
            if playable {
                data["action"] = json!(format!("play/{i}"));
            }
            data
        })
        .collect()
}

fn button(action: &str, label: &str) -> Value {
    json!({"action": action, "label": label})
}

fn choice(action: &str, prefix: &str, len: usize) -> Option<usize> {
    let index = action.strip_prefix(prefix)?;
    (0..len).find(|i| i.to_string() == index)
}

struct Table {
    hands: [Vec<Card>; 4],
    vira: Option<Card>,
    leader: usize,
    plays: Vec<Card>,
}

impl Table {
    fn new(size: usize, leader: usize, fixed: bool) -> Self {
        let mut cards = deck();
        Self {
            hands: std::array::from_fn(|_| cards.split_off(cards.len() - size)),
            vira: if fixed { None } else { cards.pop() },
            leader,
            plays: Vec::with_capacity(4),
        }
    }

    fn actor(&self) -> usize {
        (self.leader + self.plays.len()) % 4
    }

    fn play(&mut self, index: usize) {
        let card = self.hands[self.actor()].remove(index);
        self.plays.push(card);
    }

    fn next(&mut self, winner: Option<usize>) {
        if let Some(seat) = winner {
            self.leader = seat;
        }
        self.plays.clear();
    }

    /// No Truco duas cartas da mesma dupla na frente não empatam a vaza.
    fn winner(&self, pairs: bool) -> Option<usize> {
        let top = self.plays.iter().map(|c| c.strength(self.vira)).max()?;
        let mut seats = self
            .plays
            .iter()
            .enumerate()
            .filter(|(_, card)| card.strength(self.vira) == top)
            .map(|(i, _)| (self.leader + i) % 4);
        let first = seats.next()?;
        if seats.any(|seat| !pairs || seat % 2 != first % 2) {
            None
        } else {
            Some(first)
        }
    }

    fn rows(&self) -> Vec<Value> {
        // A mesa vazia mostra a referência pública da variante. Depois
        // da saída, o lembrete textual deixa espaço para as cartas jogadas.
        let mut reference = Vec::new();
        if self.plays.is_empty() {
            match self.vira {
                Some(card) => reference.push(card),
                None => reference.extend([Card(4, '♣'), Card(7, '♥'), Card(1, '♠'), Card(7, '♦')]),
            }
        }
        let hint = match self.vira {
            Some(card) => format!(
                "Vira {}  ·  Manilha {}",
                card.face(),
                rank_label(card.trump())
            ),
            None => "Manilhas  ·  4♣  7♥  A♠  7♦".into(),
        };
        let title = if self.plays.is_empty() {
            format!("{} abre a vaza", NAMES[self.leader])
        } else {
            (0..self.plays.len())
                .map(|i| NAMES[(self.leader + i) % 4])
                .collect::<Vec<_>>()
                .join(" → ")
        };
        vec![
            json!({"title": hint, "cards":display_cards(&reference, false, false)}),
            json!({"title": title, "cards": display_cards(&self.plays, false, false)}),
        ]
    }
}

#[cfg(test)]
mod tests;
