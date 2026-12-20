use super::*;

const TEAM: [&str; 2] = ["Sua dupla", "Bia e Duda"];

#[derive(Clone, Copy, PartialEq, Eq)]
enum Phase {
    Play,
    Offer(usize), // cadeira que pediu aumento
    Special,
    EndTrick,
    EndHand,
    Over,
}

pub(super) struct Truco {
    mineiro: bool,
    score: [usize; 2],
    starter: usize,
    table: Table,
    phase: Phase,
    tricks: Vec<Option<usize>>, // dupla vencedora de cada vaza, None se amarrou
    level: usize,
    last_raise: Option<usize>, // somente a outra dupla pode aumentar de novo
    special: Option<usize>,
    blind: bool,
    message: String,
}

impl Truco {
    pub(super) fn new(mineiro: bool) -> Self {
        Self {
            mineiro,
            score: [0, 0],
            starter: 0,
            table: Table::new(3, 0, mineiro),
            phase: Phase::Play,
            tricks: Vec::with_capacity(3),
            level: 0,
            last_raise: None,
            special: None,
            blind: false,
            message: "Você e Caio contra Bia e Duda.".into(),
        }
    }

    fn values(&self) -> [usize; 5] {
        if self.mineiro {
            [2, 4, 6, 10, 12]
        } else {
            [1, 3, 6, 9, 12]
        }
    }

    fn target(&self) -> usize {
        12 - self.values()[0]
    }

    fn deal(&mut self) {
        self.level = 0;
        self.last_raise = None;
        self.tricks.clear();
        self.starter = (self.starter + 1) % 4;
        self.table = Table::new(3, self.starter, self.mineiro);
        self.phase = Phase::Play;
        self.message = "Nova mão. Você joga com Caio.".into();
        self.special = self.score.iter().position(|&s| s == self.target());
        self.blind = self.score == [self.target(); 2];
        if self.blind {
            self.message = "Mão de ferro! Escolha sem olhar.".into();
        } else if self.special == Some(0) {
            self.phase = Phase::Special;
            self.message = format!("Confira a mão de Caio. Jogar vale {}.", self.values()[1]);
        } else if self.special == Some(1) {
            // Somente na mão especial os parceiros podem ver as duas mãos.
            if self.confidence(1) + self.confidence(3) >= 16 {
                self.level = 1;
                self.message = "Bia e Duda aceitaram jogar.".into();
            } else {
                self.finish(Some(0), "Bia e Duda correram.");
            }
        }
    }

    fn can_raise(&self) -> bool {
        self.special.is_none()
            && self.level < self.values().len() - 1
            && self.last_raise != Some(self.table.actor() % 2)
    }

    fn finish(&mut self, winner: Option<usize>, reason: &str) {
        if let Some(team) = winner {
            let pts = self.values()[self.level];
            self.score[team] += pts;
            self.message = format!("{reason} {} +{pts}.", TEAM[team]);
            if self.score[team] >= 12 {
                self.phase = Phase::Over;
                return;
            }
        } else {
            self.message = "Três empates. Ninguém pontuou.".into();
        }
        self.phase = Phase::EndHand;
    }

    fn end_trick(&mut self) {
        let team = self.table.winner(true).map(|seat| seat % 2);
        self.tricks.push(team);
        let reason = match team {
            Some(0) => "Vaza nossa.",
            Some(_) => "Vaza delas.",
            None => "Vaza empatada.",
        };
        // Uma vaza ganha e um empate bastam. Se cada dupla fez uma,
        // a terceira decide e, se ela amarrar, leva quem fez a primeira.
        match self.tricks.as_slice() {
            [a, b] if a.is_some() && (a == b || b.is_none()) => self.finish(*a, reason),
            [None, Some(b)] => self.finish(Some(*b), reason),
            [a, _, c] => self.finish(c.or(*a), reason),
            _ => {
                self.phase = Phase::EndTrick;
                self.message = reason.into();
            }
        }
    }

    fn confidence(&self, seat: usize) -> usize {
        let mut ranks: Vec<_> = self.table.hands[seat]
            .iter()
            .map(|card| card.strength(self.table.vira))
            .collect();
        ranks.sort_unstable_by(|a, b| b.cmp(a));
        ranks.first().copied().unwrap_or(0) + ranks.get(1).copied().unwrap_or(0) / 3
    }

    fn ai_card(&self) -> usize {
        if self.blind {
            return 0;
        }
        let t = &self.table;
        let seat = t.actor();
        let hand = &t.hands[seat];
        let mut order: Vec<_> = (0..hand.len()).collect();
        order.sort_by_key(|&i| hand[i].strength(t.vira));
        if t.plays.is_empty() {
            return *order.last().unwrap();
        }
        if t.winner(true).is_some_and(|w| w % 2 == seat % 2) {
            return order[0];
        }
        let top = t.plays.iter().map(|c| c.strength(t.vira)).max().unwrap();
        order
            .iter()
            .copied()
            .find(|&i| hand[i].strength(t.vira) > top)
            .unwrap_or(order[0])
    }

    fn accept(&mut self, caller: usize) {
        self.level += 1;
        self.last_raise = Some(caller % 2);
        self.phase = Phase::Play;
        self.message = format!("Pedido aceito. Vale {}.", self.values()[self.level]);
    }

    fn bots(&mut self) {
        loop {
            match self.phase {
                Phase::Offer(caller) if caller % 2 == 0 => {
                    let responder = (caller + 1) % 4;
                    let power = self.confidence(responder);
                    if power < 5 + self.level {
                        self.finish(Some(0), "Elas correram.");
                    } else {
                        self.accept(caller);
                        if power >= 13 + self.level && self.level < 4 {
                            self.phase = Phase::Offer(responder);
                        }
                    }
                }
                Phase::Play => {
                    if self.table.plays.len() == 4 {
                        self.end_trick();
                        break;
                    }
                    let seat = self.table.actor();
                    if seat == 0 {
                        break;
                    }
                    if self.can_raise() && self.confidence(seat) >= 12 + self.level {
                        self.phase = Phase::Offer(seat);
                    } else {
                        self.table.play(self.ai_card());
                    }
                }
                _ => break,
            }
        }
    }

    pub(super) fn act(&mut self, action: &str) -> bool {
        match (self.phase, action) {
            (Phase::EndHand, "next") => self.deal(),
            (Phase::EndTrick, "next") => {
                self.table.next(self.table.winner(true));
                self.phase = Phase::Play;
            }
            (Phase::Special, "fold") => self.finish(Some(1), "Sua dupla correu."),
            (Phase::Special, "accept") => {
                self.level = 1;
                self.phase = Phase::Play;
                self.message = "Sua dupla aceitou jogar.".into();
            }
            (Phase::Offer(caller), "accept") => self.accept(caller),
            (Phase::Offer(_), "fold") => self.finish(Some(1), "Sua dupla correu."),
            (Phase::Offer(caller), "raise") if self.level < 3 => {
                self.accept(caller);
                self.phase = Phase::Offer(0);
            }
            (Phase::Play, "raise") if self.can_raise() => self.phase = Phase::Offer(0),
            (Phase::Play, _) => {
                let Some(index) = choice(action, "play/", self.table.hands[0].len()) else {
                    return false;
                };
                self.table.play(index);
            }
            _ => return false,
        }
        self.bots();
        true
    }

    pub(super) fn view(&self) -> Value {
        let values = self.values();
        let mut rows = self.table.rows();
        if self.phase == Phase::Special {
            rows.push(json!({"title":"Caio · seu parceiro", "cards":display_cards(&self.table.hands[2], false, false)}));
        }
        let mut buttons = Vec::new();
        let status = match self.phase {
            Phase::Play => {
                if self.can_raise() {
                    let call = if self.level == 0 {
                        "Truco!"
                    } else {
                        "Aumentar"
                    };
                    buttons.push(button(
                        "raise",
                        &format!("{call} · {}", values[self.level + 1]),
                    ));
                }
                format!("Vaza {} · Jogue uma carta", self.tricks.len() + 1)
            }
            Phase::Offer(caller) => {
                buttons.push(button("accept", "Aceitar"));
                buttons.push(button("fold", "Correr"));
                if self.level < 3 {
                    buttons.push(button(
                        "raise",
                        &format!("Pedir {}", values[self.level + 2]),
                    ));
                }
                format!("{} pediu {}!", NAMES[caller], values[self.level + 1])
            }
            Phase::Special => {
                buttons.push(button("accept", "Jogar"));
                buttons.push(button("fold", "Correr"));
                format!("Mão de {}", self.target())
            }
            Phase::EndTrick => {
                buttons.push(button("next", "Próxima vaza"));
                format!("Fim da {}ª vaza", self.tricks.len())
            }
            Phase::EndHand => {
                buttons.push(button("next", "Próxima mão"));
                "Fim da mão".into()
            }
            Phase::Over if self.score[0] >= 12 => "Sua dupla venceu!".into(),
            Phase::Over => "Bia e Duda venceram".into(),
        };
        let variant = if self.mineiro {
            "Manilhas fixas da maior para a menor: 4♣, 7♥, A♠ e 7♦. A mão vale 2 e pode subir para 4, 6, 10 e 12."
        } else {
            "A carta seguinte à vira é a manilha (depois do 3 vem o 4). Entre manilhas, ♣ vence ♥, depois ♠ e ♦. A mão vale 1 e pode subir para 3, 6, 9 e 12."
        };
        let rules = format!(
            "Você e Caio contra Bia e Duda. Cheguem a 12 pontos. Em cada vaza todos jogam uma carta. A maior vence e abre a próxima. Duas vazas ganham a mão. Se uma empatar, a primeira vitória decide. Três empates anulam a mão.\n\nA força cresce de 4, 5, 6, 7, Q, J, K, A, 2 e 3 até as manilhas. {variant}\n\nSó a dupla que recebeu o pedido pode subir de novo. Correr dá ao adversário o valor anterior. Com {} pontos, veja a mão do parceiro e escolha correr ou jogar por {}, sem aumentos. Se ambas chegaram a {}, jogam às cegas.",
            self.target(),
            values[1],
            self.target()
        );
        let tally = self
            .tricks
            .iter()
            .map(|v| match v {
                Some(0) => "Nós",
                Some(_) => "Elas",
                None => "Empate",
            })
            .collect::<Vec<_>>()
            .join(" · ");
        if !tally.is_empty() {
            rows.push(json!({"title":format!("Vazas · {tally}"), "cards":[]}));
        }
        json!({
            "score":format!("Nós {} × {} Elas  ·  Vale {}", self.score[0], self.score[1], values[self.level]),
            "status":status, "rules":rules, "rows":rows, "message":self.message,
            "hand":display_cards(&self.table.hands[0], self.phase == Phase::Play, self.blind),
            "buttons":buttons, "over":self.phase == Phase::Over,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn first_decisive_trick_breaks_a_tie() {
        let mut game = Truco::new(true);
        game.table.plays = SUITS.map(|s| Card(3, s)).to_vec();
        game.tricks = vec![Some(0), Some(1)];
        game.end_trick();
        assert!(game.phase == Phase::EndHand);
        assert_eq!(game.score, [2, 0]);
        game.tricks = vec![Some(1)];
        game.end_trick();
        assert_eq!(game.score, [2, 2]);
        game.tricks = vec![None, None];
        game.end_trick();
        assert_eq!(game.score, [2, 2]);
        game.tricks = vec![None];
        game.table.plays[1] = Card(4, '♣');
        game.end_trick();
        assert_eq!(game.score, [2, 4]);
    }

    #[test]
    fn special_hand_can_decline_then_both_sides_play_blind() {
        for mineiro in [true, false] {
            let mut game = Truco::new(mineiro);
            game.score = [game.target(), 0];
            game.deal();
            assert!(game.phase == Phase::Special);
            assert_eq!(game.view()["rows"][2]["cards"].as_array().unwrap().len(), 3);
            assert!(!game.act("raise"));
            assert!(game.act("fold"));
            assert_eq!(game.score[1], game.values()[0]);
            game.score[1] = game.target();
            assert!(game.act("next"));
            assert!(game.blind);
            assert!(!game.act("raise"));
            for card in game.view()["hand"].as_array().unwrap() {
                assert_eq!(card["face"], "?");
            }
        }
    }

    #[test]
    fn folding_costs_the_previously_accepted_value() {
        let mut game = Truco::new(false);
        game.table.vira = Some(Card(3, '♦'));
        game.table.hands[1] = vec![Card(4, '♣'), Card(3, '♠'), Card(2, '♦')];
        assert!(game.act("raise"));
        assert!(game.phase == Phase::Offer(1));
        assert_eq!(game.level, 1);
        assert!(!game.act("play/0"));
        assert!(game.act("fold"));
        assert_eq!(game.score, [0, 3]);
    }

    #[test]
    fn mineiro_raises_stop_at_twelve_and_the_same_team_cannot_raise_twice() {
        let mut game = Truco::new(true);
        assert_eq!(game.values(), [2, 4, 6, 10, 12]);
        game.table.hands[1] = vec![Card(3, '♣'), Card(2, '♣'), Card(7, '♣')];
        assert!(game.act("raise"));
        assert_eq!(game.level, 1);
        assert!(!game.act("raise"));
        game.phase = Phase::Offer(1);
        assert!(game.act("raise"));
        assert_eq!(game.level, 3);
        game.phase = Phase::Offer(3);
        assert!(!game.act("raise"));
        assert!(game.act("accept"));
        assert_eq!(game.level, 4);
        assert!(!game.act("raise"));
    }
}
