//! Buraco aberto em duplas, Cacheta e Pife. As regras da variante ficam no
//! próprio jogo. Cada carta tem identidade física, inclusive na segunda cópia.
use super::{Crew, Intent, Match, shuffle, verdict};
use serde_json::{Value, json};

#[path = "rummy/buraco.rs"]
mod buraco;
#[path = "rummy/closed.rs"]
mod closed;
use buraco::Team;
use closed::Groups;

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

/// Uma linha do histórico. Quem agiu lê a carta que comprou, os outros não.
struct Line {
    seat: usize,
    mine: String,
    others: String,
    /// A pessoa começou a vez aqui: o que veio antes ela já leu.
    opens: bool,
}

/// O que é só da tela de quem segura este aparelho e não viaja em rede.
#[derive(Default)]
struct Desk {
    seat: usize,
    selected: Vec<Card>,
    by_rank: bool,
}

pub struct Rummy {
    game: Game,
    crew: Crew,
    phase: Phase,
    turn: usize,
    hands: [Vec<Card>; 4],
    deck: Vec<Card>,
    pile: Vec<Card>,
    duos: [Team; 2],
    vira: Option<Card>,
    scores: [u8; 4],
    round: usize,
    // A compra de uma só carta aberta não pode ser imediatamente devolvida.
    blocked: Option<Card>,
    desk: Desk,
    log: Vec<Line>,
    result: String,
    /// Quem bateu, ou nulo se o monte acabou antes.
    winner: Option<usize>,
    /// Pontos das duplas no fim do Buraco.
    finals: Option<[i32; 2]>,
    winning_groups: Vec<Vec<Card>>,
}

const LOG_LINES: usize = 24;

impl Rummy {
    pub fn new(game: &str, crew: Crew) -> Self {
        let mut this = Self {
            game: match game {
                "buraco" => Game::Buraco,
                "cacheta" => Game::Cacheta,
                "pife" => Game::Pife,
                _ => unreachable!("unknown rummy variant"),
            },
            crew,
            phase: Phase::Draw,
            turn: 0,
            hands: Default::default(),
            deck: vec![],
            pile: vec![],
            duos: Default::default(),
            vira: None,
            scores: [0; 4],
            round: 0,
            blocked: None,
            desk: Desk::default(),
            log: vec![],
            result: String::new(),
            winner: None,
            finals: None,
            winning_groups: vec![],
        };
        this.deal();
        this
    }

    fn deal(&mut self) {
        self.phase = Phase::Draw;
        self.result.clear();
        self.winner = None;
        self.winning_groups.clear();
        self.log.clear();
        self.blocked = None;
        self.desk.selected.clear();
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
        self.turn = self.round % 4;
        self.round += 1;
        self.bots();
    }

    /// A mão na ordem em que a pessoa a arrumou. A ordem guardada no jogo é a
    /// mesma em todos os aparelhos, porque a máquina decide a partir dela.
    fn arranged(&self, me: usize) -> Vec<Card> {
        let by_rank = self.desk.seat == me && self.desk.by_rank;
        let mut hand = self.hands[me].clone();
        hand.sort_by_key(|c| {
            if by_rank {
                (c.rank(), c.suit(), c.0)
            } else {
                (c.suit(), c.rank(), c.0)
            }
        });
        hand
    }

    fn selected(&self, me: usize) -> &[Card] {
        if self.desk.seat == me {
            &self.desk.selected
        } else {
            &[]
        }
    }

    fn wild(&self) -> Option<u8> {
        self.vira.map(|c| c.rank() % 13 + 1)
    }

    fn note(&mut self, seat: usize, mine: String, others: String, opens: bool) {
        if self.log.len() == LOG_LINES {
            self.log.remove(0);
        }
        self.log.push(Line {
            seat,
            mine,
            others,
            opens,
        });
    }

    fn tell(&mut self, seat: usize, what: &str) {
        let line = format!("{{{seat}}} {what}");
        self.note(seat, line.clone(), line, false);
    }

    /// `{p}` é quem lê com o parceiro e `{r}`, a outra dupla.
    fn read(&self, phrase: &str, me: usize) -> String {
        let pair = |a: usize| format!("{{{}}} e {{{}}}", a % 4, (a + 2) % 4);
        let phrase = phrase
            .replace("{p}", &pair(me))
            .replace("{r}", &pair(me + 1));
        self.crew.fill(&phrase, me)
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
        if !self.crew.bot(player) {
            let drawn = self.hands[player].last().unwrap().face();
            let (mine, others) = if open {
                let line = format!("{{{player}}} pegou o descarte.");
                (line.clone(), line)
            } else {
                (
                    format!("Você comprou {drawn}."),
                    format!("{{{player}}} comprou uma carta."),
                )
            };
            self.note(player, mine, others, true);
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
        self.blocked = None;
        self.phase = Phase::Draw;
        self.turn = (player + 1) % 4;
        self.tell(player, &format!("descartou {}.", card.face()));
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

    /// A máquina joga até a vez de uma pessoa. Ela só avalia a própria mão e a
    /// mesa pública; o monte só é consultado depois da escolha entre compra e
    /// descarte. Pode assumir uma vez já começada por quem saiu.
    fn bots(&mut self) {
        while matches!(self.phase, Phase::Draw | Phase::Play) && self.crew.bot(self.turn) {
            let player = self.turn;
            let fresh = self.phase == Phase::Draw;
            let card = if self.game == Game::Buraco {
                if fresh {
                    self.buraco_draw(player);
                }
                Some(self.buraco_play(player))
            } else {
                if fresh {
                    self.closed_draw(player);
                }
                self.closed_choice(player)
            };
            match card {
                Some(c) => self.discard(player, c),
                // A Cacheta permite bater com dez, sem descarte.
                None => self.finish_closed(player),
            }
        }
    }

    fn toggle(&mut self, id: &str) -> bool {
        let Some(card) = parse_card(id).filter(|c| self.hands[self.desk.seat].contains(c)) else {
            return false;
        };
        let selected = &mut self.desk.selected;
        if selected.contains(&card) {
            selected.retain(|&c| c != card);
        } else {
            if self.game != Game::Buraco {
                selected.clear();
            }
            selected.push(card);
        }
        true
    }

    fn can_finish_ten(&self, player: usize) -> bool {
        self.game == Game::Cacheta
            && self.phase == Phase::Play
            && self.turn == player
            && Groups::new(&self.hands[player], self.wild())
                .win()
                .is_some()
    }

    fn rules(&self, me: usize) -> String {
        let rules = match self.game {
            Game::Buraco => {
                "Buraco aberto • {p} contra {r}. Dois baralhos, 11 cartas por pessoa. Compre uma carta ou todo o lixo. Se pegar só uma do lixo, não devolva essa carta. Toque nas cartas e baixe sequências do mesmo naipe (3+), ou encaixe na sua dupla. Ás baixo ou alto. Um 2 pode substituir uma carta. Descarte uma por turno. Ao esvaziar a mão pegue o morto da dupla. Sem descarte, continue jogando. Para bater, faça uma canastra limpa (7+ sem substituição), use o morto e descarte a última carta. A compra final encerra a mão após o descarte. Ganha a dupla de maior pontuação. Cartas baixadas somam e as da mão descontam (A 15, 2 e 8 a K 10, demais 5). Limpa +200, suja +100, batida +100, morto não usado −100."
            }
            Game::Pife => {
                "Pife rápido • Dois baralhos, sem curingas. Compre uma carta do monte ou a última descartada. Toque numa carta e descarte. Não devolva a carta que pegou do descarte. A batida é automática se sobrarem 3 jogos de 3 cartas, sem repetir cartas entre jogos. Vale trinca de mesmo valor e naipes diferentes ou sequência de mesmo naipe. Ás antes do 2 ou após o K. Só se bate na própria vez. Sem batida até a última compra há empate."
            }
            Game::Cacheta => {
                "Cacheta • Primeiro a 3 pontos. Compre do monte ou do topo do descarte e toque na carta a descartar. Não devolva a carta que pegou do descarte. O valor após a vira (A após K) é curinga em todos os naipes, até um por jogo. Faça trincas de mesmo valor e naipes distintos ou sequências do mesmo naipe, com ás baixo ou alto. Batida automática com 3 jogos de 3 após descartar vale 1. Bater com 10 sem descarte (dois trios e um jogo de 4) vale 2. Só se bate na própria vez. Sem batida até a última compra ninguém pontua."
            }
        };
        self.read(rules, me)
    }

    fn actions(&self, me: usize) -> Vec<Value> {
        let mut buttons = Vec::new();
        let selected = self.selected(me);
        match self.phase {
            Phase::Over => return buttons,
            Phase::Between => return vec![button("Próxima mão", "next")],
            _ if self.turn != me => {}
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
                    self.buraco_actions(me, &mut buttons);
                } else if self.can_finish_ten(me) {
                    buttons.push(button("Bater com 10", "finish"));
                }
                if selected.len() == 1 && self.can_discard(me, selected[0]) {
                    buttons.push(button(
                        &format!("Descartar {}", selected[0].face()),
                        "discard",
                    ));
                }
                if !selected.is_empty() {
                    buttons.push(button("Desmarcar", "clear"));
                }
                buttons.push(button("Dica", "hint"));
            }
        }
        buttons.push(button(
            if self.desk.seat == me && self.desk.by_rank {
                "Por naipe"
            } else {
                "Por valor"
            },
            "sort",
        ));
        buttons
    }

    /// O que aconteceu desde que esta pessoa começou a última vez dela.
    fn story(&self, me: usize) -> String {
        let since = self
            .log
            .iter()
            .rposition(|l| l.opens && l.seat == me)
            .unwrap_or(0);
        self.log[since..]
            .iter()
            .map(|l| self.crew.fill(if l.seat == me { &l.mine } else { &l.others }, me))
            .collect::<Vec<_>>()
            .join(" ")
    }
}

impl Match for Rummy {
    fn intent(&mut self, me: usize, action: &str) -> Intent {
        self.desk.seat = me;
        if action == "sort" {
            self.desk.by_rank = !self.desk.by_rank;
            return Intent::Local;
        }
        if self.phase != Phase::Play || self.turn != me {
            return Intent::Act(action.to_owned());
        }
        let ids = |cards: &[Card]| {
            cards
                .iter()
                .map(|c| c.0.to_string())
                .collect::<Vec<_>>()
                .join(",")
        };
        let selected = &self.desk.selected;
        let done = match action {
            "clear" => {
                self.desk.selected.clear();
                true
            }
            "hint" => {
                self.desk.selected = if self.game == Game::Buraco {
                    self.buraco_hint(me)
                } else {
                    vec![Groups::new(&self.hands[me], self.wild()).discard(self.blocked)]
                };
                true
            }
            "discard" if selected.len() == 1 => {
                return Intent::Act(format!("discard:{}", selected[0].0));
            }
            "lay" => return Intent::Act(format!("lay:{}", ids(selected))),
            _ if action.starts_with("add:") => {
                return Intent::Act(format!("{action}:{}", ids(selected)));
            }
            _ => match action.strip_prefix("card:") {
                Some(id) => self.toggle(id),
                None => return Intent::Act(action.to_owned()),
            },
        };
        if done { Intent::Local } else { Intent::Refused }
    }

    fn act(&mut self, seat: usize, action: &str) -> bool {
        if seat >= 4 || self.crew.bot(seat) {
            return false;
        }
        match self.phase {
            Phase::Over => return false,
            Phase::Between => {
                if action != "next" {
                    return false;
                }
                self.deal();
                return true;
            }
            _ if seat != self.turn => return false,
            Phase::Draw => {
                return match action {
                    "draw" => self.draw(seat, false),
                    "take" => self.draw(seat, true),
                    _ => false,
                };
            }
            Phase::Play => {}
        }
        if let Some(id) = action.strip_prefix("discard:") {
            let Some(card) = parse_card(id).filter(|&c| self.can_discard(seat, c)) else {
                return false;
            };
            self.discard(seat, card);
        } else if action == "finish" && self.can_finish_ten(seat) {
            self.finish_closed(seat);
        } else if self.game == Game::Buraco {
            let (target, ids) = if let Some(ids) = action.strip_prefix("lay:") {
                (None, ids)
            } else if let Some((i, ids)) = action
                .strip_prefix("add:")
                .and_then(|rest| rest.split_once(':'))
            {
                let Ok(i) = i.parse() else { return false };
                (Some(i), ids)
            } else {
                return false;
            };
            let Some(cards) = ids.split(',').map(parse_card).collect::<Option<Vec<_>>>() else {
                return false;
            };
            // Uma carta citada duas vezes, ou que não está na mão, é forjada.
            let owned = cards
                .iter()
                .enumerate()
                .all(|(i, c)| self.hands[seat].contains(c) && !cards[..i].contains(c));
            let Some(play) = owned
                .then(|| self.play_for(seat, &cards, target))
                .flatten()
            else {
                return false;
            };
            self.lay(seat, play);
        } else {
            return false;
        }
        if self.desk.seat == seat {
            self.desk.selected.clear();
        }
        self.bots();
        true
    }

    fn vacate(&mut self, seat: usize) {
        self.crew.leave(seat);
        self.bots();
    }

    fn view(&self, me: usize) -> Value {
        let mine = self.turn == me;
        let playing = self.phase == Phase::Play && mine;
        let selected = self.selected(me);
        let score = if self.game == Game::Buraco {
            self.buraco_score(me)
        } else {
            self.closed_score(me)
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
            self.buraco_rows(me, &mut rows);
        } else {
            for group in &self.winning_groups {
                rows.push(row("Batida", group));
            }
        }
        let hand: Vec<_> = self
            .arranged(me)
            .iter()
            .map(|c| {
                let mut card = c.view();
                if playing {
                    card["action"] = json!(format!("card:{}", c.0));
                    card["selected"] = json!(selected.contains(c));
                }
                card
            })
            .collect();
        let status = match self.phase {
            Phase::Between | Phase::Over => self.ending(me),
            _ if !mine => format!("Vez de {}", self.crew.name(self.turn, me)),
            Phase::Draw => "Sua vez • Compre uma carta ou pegue o descarte.".into(),
            Phase::Play if self.can_finish_ten(me) => "Você pode bater com 10!".into(),
            Phase::Play if selected.len() == 1 && self.blocked == Some(selected[0]) => {
                "Não devolva a carta recém-retirada do descarte.".into()
            }
            Phase::Play if self.game == Game::Buraco => {
                "Marque cartas para baixar ou uma para descartar.".into()
            }
            Phase::Play => "Escolha uma carta para descartar.".into(),
        };
        let over = self.phase == Phase::Over;
        let counts: Vec<_> = self.crew.around(me).map(|s| self.hands[s].len()).collect();
        let turn = matches!(self.phase, Phase::Draw | Phase::Play)
            .then(|| self.crew.from(self.turn, me));
        let mut view = json!({
            "names": self.crew.names(me), "turn": turn, "counts": counts,
            "rules":self.rules(me), "score":score, "status":status,
            "message":self.story(me), "rows":rows, "hand":hand, "buttons":self.actions(me),
            "over":over
        });
        let (won, draw) = match self.finals {
            Some(f) => (f[me % 2] > f[1 - me % 2], f[0] == f[1]),
            None => (self.winner == Some(me), self.winner.is_none()),
        };
        verdict(&mut view, over, won, draw);
        view
    }
}

fn parse_card(id: &str) -> Option<Card> {
    // Só a forma que a tela escreve: "7", nunca "+7" ou "007".
    let n = id.parse::<u8>().ok().filter(|&n| n < 104)?;
    (n.to_string() == id).then_some(Card(n))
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

    /// Um toque de quem está na cadeira 0, como a tela o aplica.
    pub(super) fn touch(game: &mut Rummy, action: &str) -> bool {
        match game.intent(0, action) {
            Intent::Refused => false,
            Intent::Local => true,
            Intent::Act(action) => game.act(0, &action),
        }
    }

    #[test]
    fn rejects_stale_or_out_of_turn_actions_without_changing_visible_state() {
        for id in ["buraco", "pife", "cacheta"] {
            let mut game = Rummy::new(id, Crew::solo(4));
            let view = game.view(0);
            for bad in ["discard", "finish", "card:0", "lay", "next"] {
                assert!(!touch(&mut game, bad));
            }
            assert_eq!(view, game.view(0));
            assert!(touch(&mut game, "draw"));
            let view = game.view(0);
            for bad in [
                "take",
                "draw",
                "card:104",
                "card:-1",
                "lay",
                "add:99999",
                "discard",
            ] {
                assert!(!touch(&mut game, bad));
            }
            assert_eq!(view, game.view(0));
        }
    }

    #[test]
    fn all_variants_can_be_played_to_completion_using_only_public_actions() {
        for id in ["buraco", "cacheta", "pife"] {
            let mut game = Rummy::new(id, Crew::solo(4));
            for _ in 0..800 {
                let view = game.view(0);
                if view["over"] == true {
                    assert!(!touch(&mut game, "draw"));
                    assert!(!view["status"].as_str().unwrap().is_empty());
                    break;
                }
                let buttons = view["buttons"].as_array().unwrap();
                let action = buttons[0]["action"].as_str().unwrap();
                assert!(!matches!(action, "sort" | "clear"), "{view}");
                assert!(touch(&mut game, action), "{id} {action} {view}");
            }
            assert_eq!(game.phase, Phase::Over, "{id}");
        }
    }
}
