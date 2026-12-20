//! Buraco aberto em duplas, Cacheta e Pife. As regras da variante ficam no
//! próprio jogo. Cada carta tem identidade física, inclusive na segunda cópia.
use super::shuffle;
use serde_json::{Value, json};

#[path = "rummy/buraco.rs"]
mod buraco;
#[path = "rummy/closed.rs"]
mod closed;
use buraco::Team;
use closed::Groups;

const PLAYERS: [&str; 4] = ["Você", "Bia", "Caio", "Dani"];
const RANKS: [&str; 13] = [
    "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K",
];

#[derive(Clone, Copy, Eq, PartialEq, Debug)]
struct Card(u8);

impl Card {
    fn suit(self) -> u8 {
        self.0 / 13 % 4
    }

    fn rank(self) -> u8 {
        self.0 % 13 + 1
    }

    fn face(self) -> String {
        format!(
            "{}{}",
            RANKS[self.0 as usize % 13],
            ["♣", "♦", "♥", "♠"][self.suit() as usize]
        )
    }

    fn view(self) -> Value {
        json!({"face":self.face()})
    }
}

#[derive(PartialEq, Clone, Copy)]
enum Game {
    Buraco,
    Cacheta,
    Pife,
}

#[derive(PartialEq, Debug)]
enum Phase {
    Draw,
    Play,
    Between,
    Over,
}

pub struct Rummy {
    game: Game,
    phase: Phase,
    hands: [Vec<Card>; 4],
    deck: Vec<Card>,
    pile: Vec<Card>,
    duos: [Team; 2],
    vira: Option<Card>,
    scores: [u8; 4],
    round: usize,
    // A compra de uma só carta aberta não pode ser imediatamente devolvida.
    blocked: Option<Card>,
    selected: Vec<Card>,
    by_rank: bool,
    log: Vec<String>,
    result: String,
    winning_groups: Vec<Vec<Card>>,
}

impl Rummy {
    pub fn new(game: &str) -> Self {
        let mut this = Self {
            game: match game {
                "buraco" => Game::Buraco,
                "cacheta" => Game::Cacheta,
                "pife" => Game::Pife,
                _ => unreachable!("unknown rummy variant"),
            },
            phase: Phase::Draw,
            hands: Default::default(),
            deck: vec![],
            pile: vec![],
            duos: Default::default(),
            vira: None,
            scores: [0; 4],
            round: 0,
            blocked: None,
            selected: vec![],
            by_rank: false,
            log: vec![],
            result: String::new(),
            winning_groups: vec![],
        };
        this.deal();
        this
    }

    fn deal(&mut self) {
        self.phase = Phase::Draw;
        self.result.clear();
        self.winning_groups.clear();
        self.log.clear();
        self.deck = (0..104).map(Card).collect();
        shuffle(&mut self.deck);
        let count = if self.game == Game::Buraco { 11 } else { 9 };
        for hand in &mut self.hands {
            *hand = self.deck.split_off(self.deck.len() - count);
        }
        if self.game == Game::Buraco {
            for team in &mut self.duos {
                team.dead = self.deck.split_off(self.deck.len() - 11);
            }
        }
        if self.game == Game::Cacheta {
            self.vira = self.deck.pop();
        }
        self.pile = self.deck.split_off(self.deck.len() - 1);
        self.sort();
        let starter = self.round % 4;
        self.round += 1;
        if starter != 0 {
            self.bots(starter);
        }
    }

    fn sort(&mut self) {
        self.hands[0].sort_by_key(|c| {
            if self.by_rank {
                (c.rank(), c.suit())
            } else {
                (c.suit(), c.rank())
            }
        });
    }

    fn wild(&self) -> Option<u8> {
        self.vira.map(|c| c.rank() % 13 + 1)
    }

    fn draw(&mut self, player: usize, open: bool) -> bool {
        let hand = &mut self.hands[player];
        if open {
            let Some(&card) = self.pile.last() else {
                return false;
            };
            if self.game == Game::Buraco {
                self.blocked = (self.pile.len() == 1).then_some(card);
                hand.append(&mut self.pile);
            } else {
                self.blocked = self.pile.pop();
                hand.push(card);
            }
        } else if let Some(card) = self.deck.pop() {
            self.blocked = None;
            hand.push(card);
        } else {
            return false;
        }
        self.phase = Phase::Play;
        if player == 0 {
            self.log.clear();
            self.log.push(if open {
                "Você pegou o descarte.".to_owned()
            } else {
                format!("Você comprou {}.", hand.last().unwrap().face())
            });
            self.sort();
        }
        true
    }

    fn can_discard(&self, player: usize, card: Card) -> bool {
        self.blocked != Some(card)
            && self.hands[player].contains(&card)
            && (self.game != Game::Buraco
                || self.hands[player].len() > 1
                || self.duos[player % 2].can_empty())
    }

    fn discard(&mut self, player: usize, card: Card) {
        debug_assert!(self.can_discard(player, card));
        self.hands[player].retain(|&c| c != card);
        self.pile.push(card);
        self.selected.clear();
        self.blocked = None;
        self.phase = Phase::Draw;
        self.log
            .push(format!("{} descartou {}.", PLAYERS[player], card.face()));
        if self.game == Game::Buraco {
            if self.hands[player].is_empty() && !self.pick_dead(player) {
                self.finish_buraco(Some(player));
            } else if self.deck.is_empty() {
                self.finish_buraco(None);
            }
        } else {
            self.finish_closed(player);
        }
    }

    /// Os bots só avaliam a própria mão e a mesa pública. O monte só é
    /// consultado depois da escolha entre compra e descarte.
    fn bots(&mut self, start: usize) {
        for player in start..4 {
            if self.phase != Phase::Draw {
                break;
            }
            let card = if self.game == Game::Buraco {
                self.buraco_bot(player)
            } else {
                self.closed_bot(player)
            };
            match card {
                Some(c) => self.discard(player, c),
                None => {
                    // A Cacheta permite bater com dez, sem descarte.
                    self.finish_closed(player);
                    break;
                }
            }
        }
    }

    fn toggle(&mut self, id: &str) -> bool {
        let Ok(n) = id.parse::<u8>() else {
            return false;
        };
        let card = Card(n);
        if !self.hands[0].contains(&card) {
            return false;
        }
        if self.selected.contains(&card) {
            self.selected.retain(|&c| c != card);
        } else {
            if self.game != Game::Buraco {
                self.selected.clear();
            }
            self.selected.push(card);
        }
        true
    }

    pub fn act(&mut self, action: &str) -> bool {
        if self.phase == Phase::Over {
            return false;
        }
        if self.phase == Phase::Between {
            if action != "next" {
                return false;
            }
            self.deal();
            return true;
        }
        if action == "sort" {
            self.by_rank = !self.by_rank;
            self.sort();
            return true;
        }
        if self.phase == Phase::Draw {
            return match action {
                "draw" => self.draw(0, false),
                "take" => self.draw(0, true),
                _ => false,
            };
        }
        if let Some(id) = action.strip_prefix("card:") {
            return self.toggle(id);
        }
        match action {
            "clear" => self.selected.clear(),
            "discard" if self.selected.len() == 1 && self.can_discard(0, self.selected[0]) => {
                self.discard(0, self.selected[0]);
                self.bots(1);
            }
            "hint" => {
                self.selected = if self.game == Game::Buraco {
                    self.buraco_hint(0)
                } else {
                    vec![Groups::new(&self.hands[0], self.wild()).discard(self.blocked)]
                };
            }
            "finish" if self.can_finish_ten() => self.finish_closed(0),
            _ if self.game == Game::Buraco => {
                let target = if action == "lay" {
                    None
                } else if let Some(n) = action.strip_prefix("add:").and_then(|s| s.parse().ok()) {
                    Some(n)
                } else {
                    return false;
                };
                let Some(play) = self.play_for(0, &self.selected, target) else {
                    return false;
                };
                self.lay(0, play);
            }
            _ => return false,
        }
        true
    }

    fn can_finish_ten(&self) -> bool {
        self.game == Game::Cacheta
            && self.phase == Phase::Play
            && Groups::new(&self.hands[0], self.wild()).win().is_some()
    }

    fn rules(&self) -> &'static str {
        match self.game {
            Game::Buraco => {
                "Buraco aberto • Você e Caio contra Bia e Dani. Dois baralhos, 11 cartas por pessoa. Compre uma carta ou todo o lixo. Se pegar só uma do lixo, não devolva essa carta. Toque nas cartas e baixe sequências do mesmo naipe (3+), ou encaixe na sua dupla. Ás baixo ou alto. Um 2 pode substituir uma carta. Descarte uma por turno. Ao esvaziar a mão pegue o morto da dupla. Sem descarte, continue jogando. Para bater, faça uma canastra limpa (7+ sem substituição), use o morto e descarte a última carta. A compra final encerra a mão após o descarte. Ganha a dupla de maior pontuação. Cartas baixadas somam e as da mão descontam (A 15, 2 e 8 a K 10, demais 5). Limpa +200, suja +100, batida +100, morto não usado −100."
            }
            Game::Pife => {
                "Pife rápido • Dois baralhos, sem curingas. Compre uma carta do monte ou a última descartada. Toque numa carta e descarte. Não devolva a carta que pegou do descarte. A batida é automática se sobrarem 3 jogos de 3 cartas, sem repetir cartas entre jogos. Vale trinca de mesmo valor e naipes diferentes ou sequência de mesmo naipe. Ás antes do 2 ou após o K. Só se bate na própria vez. Sem batida até a última compra há empate."
            }
            Game::Cacheta => {
                "Cacheta • Primeiro a 3 pontos. Compre do monte ou do topo do descarte e toque na carta a descartar. Não devolva a carta que pegou do descarte. O valor após a vira (A após K) é curinga em todos os naipes, até um por jogo. Faça trincas de mesmo valor e naipes distintos ou sequências do mesmo naipe, com ás baixo ou alto. Batida automática com 3 jogos de 3 após descartar vale 1. Bater com 10 sem descarte (dois trios e um jogo de 4) vale 2. Só se bate na própria vez. Sem batida até a última compra ninguém pontua."
            }
        }
    }

    fn actions(&self) -> Vec<Value> {
        let mut buttons = Vec::new();
        match self.phase {
            Phase::Over => return buttons,
            Phase::Between => return vec![button("Próxima mão", "next")],
            Phase::Draw => {
                buttons.push(button("Comprar", "draw"));
                if let Some(top) = self.pile.last() {
                    let label = if self.game == Game::Buraco {
                        format!("Lixo ({})", self.pile.len())
                    } else {
                        format!("Pegar {}", top.face())
                    };
                    buttons.push(button(&label, "take"));
                }
            }
            Phase::Play => {
                if self.game == Game::Buraco {
                    self.buraco_actions(&mut buttons);
                } else if self.can_finish_ten() {
                    buttons.push(button("Bater com 10", "finish"));
                }
                if self.selected.len() == 1 && self.can_discard(0, self.selected[0]) {
                    buttons.push(button(
                        &format!("Descartar {}", self.selected[0].face()),
                        "discard",
                    ));
                }
                if !self.selected.is_empty() {
                    buttons.push(button("Desmarcar", "clear"));
                }
                buttons.push(button("Dica", "hint"));
            }
        }
        buttons.push(button(
            if self.by_rank {
                "Por naipe"
            } else {
                "Por valor"
            },
            "sort",
        ));
        buttons
    }

    pub fn view(&self) -> Value {
        let playing = self.phase == Phase::Play;
        let score = if self.game == Game::Buraco {
            self.buraco_score()
        } else {
            self.closed_score()
        };
        let mut rows = vec![];
        let pile = if self.game == Game::Buraco {
            &self.pile[..]
        } else {
            self.pile
                .last()
                .map(std::slice::from_ref)
                .unwrap_or_default()
        };
        let title = format!("Monte {}  •  Descarte", self.deck.len());
        rows.push(row(&title, pile));
        if self.game == Game::Buraco {
            self.buraco_rows(&mut rows);
        } else {
            for group in &self.winning_groups {
                rows.push(row("Batida", group));
            }
        }
        let hand: Vec<_> = self.hands[0]
            .iter()
            .map(|c| {
                let mut card = c.view();
                if playing {
                    card["action"] = json!(format!("card:{}", c.0));
                    card["selected"] = json!(self.selected.contains(c));
                }
                card
            })
            .collect();
        let status = match self.phase {
            Phase::Between | Phase::Over => &self.result,
            Phase::Draw => "Sua vez • Compre uma carta ou pegue o descarte.",
            Phase::Play if self.can_finish_ten() => "Você pode bater com 10!",
            Phase::Play if self.selected.len() == 1 && self.blocked == Some(self.selected[0]) => {
                "Não devolva a carta recém-retirada do descarte."
            }
            Phase::Play if self.game == Game::Buraco => {
                "Marque cartas para baixar ou uma para descartar."
            }
            Phase::Play => "Escolha uma carta para descartar.",
        };
        json!({
            "rules":self.rules(), "score":score, "status":status,
            "message":self.log.join(" "), "rows":rows, "hand":hand, "buttons":self.actions(),
            "over":self.phase == Phase::Over
        })
    }
}

fn row(title: &str, cards: &[Card]) -> Value {
    json!({"title":title, "cards": cards.iter().map(|c| c.view()).collect::<Vec<_>>()})
}

fn button(label: &str, action: &str) -> Value {
    json!({"label":label, "action":action})
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_stale_or_out_of_turn_actions_without_changing_visible_state() {
        for id in ["buraco", "pife", "cacheta"] {
            let mut game = Rummy::new(id);
            let view = game.view();
            for bad in ["discard", "finish", "card:0", "lay", "next"] {
                assert!(!game.act(bad));
            }
            assert_eq!(view, game.view());
            assert!(game.act("draw"));
            let view = game.view();
            for bad in [
                "take",
                "draw",
                "card:104",
                "card:-1",
                "lay",
                "add:99999",
                "discard",
            ] {
                assert!(!game.act(bad));
            }
            assert_eq!(view, game.view());
        }
    }

    #[test]
    fn all_variants_can_be_played_to_completion_using_only_public_actions() {
        for id in ["buraco", "cacheta", "pife"] {
            let mut game = Rummy::new(id);
            for _ in 0..800 {
                let view = game.view();
                if view["over"] == true {
                    assert!(!game.act("draw"));
                    assert!(!view["status"].as_str().unwrap().is_empty());
                    break;
                }
                let buttons = view["buttons"].as_array().unwrap();
                let action = buttons[0]["action"].as_str().unwrap();
                assert!(!matches!(action, "sort" | "clear"), "{view}");
                assert!(game.act(action), "{id} {action} {view}");
            }
            assert_eq!(game.phase, Phase::Over, "{id}");
        }
    }
}
