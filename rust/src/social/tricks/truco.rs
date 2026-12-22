use super::*;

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
    crew: Crew,
    score: [usize; 2],
    starter: usize,
    table: Table,
    phase: Phase,
    tricks: Vec<Option<usize>>, // dupla vencedora de cada vaza, None se amarrou
    level: usize,
    last_raise: Option<usize>, // somente a outra dupla pode aumentar de novo
    special: Option<usize>,
    blind: bool,
    /// O que cada dupla lê. A mesma jogada é "vaza nossa" para uma e "vaza
    /// delas" para a outra.
    message: [String; 2],
}

/// A outra dupla, pelos nomes.
const RIVALS: [&str; 2] = ["{1} e {3}", "{0} e {2}"];

impl Truco {
    pub(super) fn new(mineiro: bool, crew: Crew) -> Self {
        let mut game = Self {
            mineiro,
            crew,
            score: [0, 0],
            starter: 0,
            table: Table::new(3, 0, mineiro),
            phase: Phase::Play,
            tricks: Vec::with_capacity(3),
            level: 0,
            last_raise: None,
            special: None,
            blind: false,
            message: Default::default(),
        };
        game.tell("{p} contra {r}.");
        game.bots();
        game
    }

    /// A mesma frase para as duas duplas. `{p}` é quem lê com o parceiro e
    /// `{r}`, a outra dupla.
    fn tell(&mut self, phrase: &str) {
        self.message = [phrase.to_owned(), phrase.to_owned()];
    }

    fn tell_each(&mut self, team: usize, ours: String, theirs: String) {
        self.message[team] = ours;
        self.message[1 - team] = theirs;
    }

    fn read(&self, phrase: &str, me: usize) -> String {
        let phrase = phrase
            .replace("{p}", &format!("{{{me}}} e {{{}}}", (me + 2) % 4))
            .replace("{r}", RIVALS[me % 2]);
        self.crew.fill(&phrase, me)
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

    /// Alguém de verdade joga por esta dupla?
    fn manned(&self, team: usize) -> bool {
        !self.crew.bot(team) || !self.crew.bot(team + 2)
    }

    fn deal(&mut self) {
        self.level = 0;
        self.last_raise = None;
        self.tricks.clear();
        self.starter = (self.starter + 1) % 4;
        self.table = Table::new(3, self.starter, self.mineiro);
        self.phase = Phase::Play;
        self.message = [
            "Nova mão. Você joga com {partner}.".into(),
            "Nova mão. Você joga com {partner}.".into(),
        ];
        self.special = self.score.iter().position(|&s| s == self.target());
        self.blind = self.score == [self.target(); 2];
        if self.blind {
            self.special = Some(0);
            self.tell("Mão de ferro! Escolha sem olhar.");
        } else if let Some(team) = self.special {
            self.phase = Phase::Special;
            let ours = format!("Confira a mão de {{partner}}. Jogar vale {}.", self.values()[1]);
            self.tell_each(team, ours, "{r} estão decidindo.".into());
        }
    }

    fn can_raise(&self) -> bool {
        self.special.is_none()
            && self.level < self.values().len() - 1
            && self.last_raise != Some(self.table.actor() % 2)
    }

    /// `ours` é a frase da dupla que ganhou os pontos, `theirs` a da outra.
    fn finish(&mut self, winner: Option<usize>, ours: &str, theirs: &str) {
        let Some(team) = winner else {
            self.tell("Três empates. Ninguém pontuou.");
            self.phase = Phase::EndHand;
            return;
        };
        let pts = self.values()[self.level];
        self.score[team] += pts;
        self.tell_each(
            team,
            format!("{ours} Sua dupla +{pts}."),
            format!("{theirs} {{r}} +{pts}."),
        );
        self.phase = if self.score[team] >= 12 {
            Phase::Over
        } else {
            Phase::EndHand
        };
    }

    fn fold(&mut self, team: usize) {
        self.finish(Some(1 - team), "Elas correram.", "Sua dupla correu.");
    }

    fn join_special(&mut self, team: usize) {
        self.level = 1;
        self.phase = Phase::Play;
        self.tell_each(
            team,
            "Sua dupla aceitou jogar.".into(),
            "{r} aceitaram jogar.".into(),
        );
    }

    fn end_trick(&mut self) {
        let team = self.table.winner(true).map(|seat| seat % 2);
        self.tricks.push(team);
        let winner = match self.tricks.as_slice() {
            [a, b] if a.is_some() && (a == b || b.is_none()) => Some(*a),
            [None, Some(b)] => Some(Some(*b)),
            [a, _, c] => Some(c.or(*a)),
            _ => None,
        };
        // A vaza que decide pode ser empate, e aí a mão é de quem fez a primeira.
        let (ours, theirs) = match team {
            None => ("Vaza empatada.", "Vaza empatada."),
            Some(t) if winner.is_none_or(|w| w == Some(t)) => ("Vaza nossa.", "Vaza delas."),
            Some(_) => ("Vaza delas.", "Vaza nossa."),
        };
        match winner {
            Some(winner) => self.finish(winner, ours, theirs),
            None => {
                self.phase = Phase::EndTrick;
                self.tell_each(team.unwrap_or(0), ours.into(), theirs.into());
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
        self.tell(&format!("Pedido aceito. Vale {}.", self.values()[self.level]));
    }

    /// A máquina joga até depender de uma pessoa.
    fn bots(&mut self) {
        loop {
            match self.phase {
                Phase::Offer(caller) if !self.manned(1 - caller % 2) => {
                    let responder = (caller + 1) % 4;
                    let power = self.confidence(responder);
                    if power < 5 + self.level {
                        self.fold(responder % 2);
                    } else {
                        self.accept(caller);
                        if power >= 13 + self.level && self.level < 4 {
                            self.phase = Phase::Offer(responder);
                        }
                    }
                }
                Phase::Special if !self.manned(self.special.unwrap()) => {
                    let team = self.special.unwrap();
                    if self.confidence(team) + self.confidence(team + 2) >= 16 {
                        self.join_special(team);
                    } else {
                        self.fold(team);
                    }
                }
                Phase::Play => {
                    if self.table.plays.len() == 4 {
                        self.end_trick();
                        break;
                    }
                    let seat = self.table.actor();
                    if !self.crew.bot(seat) {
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

    /// Esta cadeira pode decidir alguma coisa agora? Num pedido, qualquer um
    /// da dupla desafiada responde.
    fn may_act(&self, seat: usize) -> bool {
        match self.phase {
            Phase::Play => seat == self.table.actor(),
            Phase::Offer(caller) => seat % 2 != caller % 2,
            Phase::Special => Some(seat % 2) == self.special,
            Phase::EndTrick | Phase::EndHand => true,
            Phase::Over => false,
        }
    }
}

impl Match for Truco {
    fn act(&mut self, seat: usize, action: &str) -> bool {
        if seat >= 4 || self.crew.bot(seat) || !self.may_act(seat) {
            return false;
        }
        match (self.phase, action) {
            (Phase::EndHand, "next") => self.deal(),
            (Phase::EndTrick, "next") => {
                self.table.next(self.table.winner(true));
                self.phase = Phase::Play;
            }
            (Phase::Special, "fold") => self.fold(seat % 2),
            (Phase::Special, "accept") => self.join_special(seat % 2),
            (Phase::Offer(caller), "accept") => self.accept(caller),
            (Phase::Offer(_), "fold") => self.fold(seat % 2),
            (Phase::Offer(caller), "raise") if self.level < 3 => {
                self.accept(caller);
                self.phase = Phase::Offer(seat);
            }
            (Phase::Play, "raise") if self.can_raise() => self.phase = Phase::Offer(seat),
            (Phase::Play, _) => {
                let Some(index) = choice(action, "play/", self.table.hands[seat].len()) else {
                    return false;
                };
                self.table.play(index);
            }
            _ => return false,
        }
        self.bots();
        true
    }

    fn vacate(&mut self, seat: usize) {
        self.crew.leave(seat);
        self.bots();
    }

    fn view(&self, me: usize) -> Value {
        let values = self.values();
        let (team, partner) = (me % 2, (me + 2) % 4);
        let mine = self.may_act(me);
        let name = |seat: usize| self.crew.name(seat, me);
        let mut rows = self.table.rows(&self.crew, me);
        if self.phase == Phase::Special && self.special == Some(team) {
            rows.push(json!({"title":format!("{} · seu parceiro", name(partner)), "cards":display_cards(&self.table.hands[partner], false, false)}));
        }
        let mut buttons = Vec::new();
        let status = match self.phase {
            Phase::Play if !mine => format!("Vez de {}", name(self.table.actor())),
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
                if mine {
                    buttons.push(button("accept", "Aceitar"));
                    buttons.push(button("fold", "Correr"));
                    if self.level < 3 {
                        buttons.push(button(
                            "raise",
                            &format!("Pedir {}", values[self.level + 2]),
                        ));
                    }
                }
                format!("{} pediu {}!", name(caller), values[self.level + 1])
            }
            Phase::Special => {
                if mine {
                    buttons.push(button("accept", "Jogar"));
                    buttons.push(button("fold", "Correr"));
                }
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
            Phase::Over if self.score[team] >= 12 => "Sua dupla venceu!".into(),
            Phase::Over => self.read("{r} venceram", me),
        };
        let variant = if self.mineiro {
            "Manilhas fixas da maior para a menor: 4♣, 7♥, A♠ e 7♦. A mão vale 2 e pode subir para 4, 6, 10 e 12."
        } else {
            "A carta seguinte à vira é a manilha (depois do 3 vem o 4). Entre manilhas, ♣ vence ♥, depois ♠ e ♦. A mão vale 1 e pode subir para 3, 6, 9 e 12."
        };
        let rules = self.read(
            &format!(
                "{{p}} contra {{r}}. Cheguem a 12 pontos. Em cada vaza todos jogam uma carta. A maior vence e abre a próxima. Duas vazas ganham a mão. Se uma empatar, a primeira vitória decide. Três empates anulam a mão.\n\nA força cresce de 4, 5, 6, 7, Q, J, K, A, 2 e 3 até as manilhas. {variant}\n\nSó a dupla que recebeu o pedido pode subir de novo. Correr dá ao adversário o valor anterior. Com {} pontos, veja a mão do parceiro e escolha correr ou jogar por {}, sem aumentos. Se ambas chegaram a {}, jogam às cegas.",
                self.target(),
                values[1],
                self.target()
            ),
            me,
        );
        let tally = self
            .tricks
            .iter()
            .map(|v| match v {
                Some(t) if *t == team => "Nós",
                Some(_) => "Elas",
                None => "Empate",
            })
            .collect::<Vec<_>>()
            .join(" · ");
        if !tally.is_empty() {
            rows.push(json!({"title":format!("Vazas · {tally}"), "cards":[]}));
        }
        let message = self.message[team].replace("{partner}", name(partner));
        let turn = match self.phase {
            Phase::Play => Some(self.crew.from(self.table.actor(), me)),
            _ => None,
        };
        let mut view = json!({
            "names": self.crew.names(me), "turn": turn,
            "score":format!("Nós {} × {} Elas  ·  Vale {}", self.score[team], self.score[1 - team], values[self.level]),
            "status":status, "rules":rules, "rows":rows, "message":self.read(&message, me),
            "hand":display_cards(&self.table.hands[me], self.phase == Phase::Play && mine, self.blind),
            "buttons":buttons, "over":self.phase == Phase::Over,
        });
        verdict(&mut view, self.phase == Phase::Over, self.score[team] >= 12, false);
        view
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn first_decisive_trick_breaks_a_tie() {
        let mut game = Truco::new(true, Crew::solo(4));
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
            let mut game = Truco::new(mineiro, Crew::solo(4));
            game.score = [game.target(), 0];
            game.deal();
            assert!(game.phase == Phase::Special);
            assert_eq!(game.view(0)["rows"][2]["cards"].as_array().unwrap().len(), 3);
            assert!(!game.act(0, "raise"));
            assert!(game.act(0, "fold"));
            assert_eq!(game.score[1], game.values()[0]);
            game.score[1] = game.target();
            assert!(game.act(0, "next"));
            assert!(game.blind);
            assert!(!game.act(0, "raise"));
            for card in game.view(0)["hand"].as_array().unwrap() {
                assert_eq!(card["face"], "?");
            }
        }
    }

    #[test]
    fn folding_costs_the_previously_accepted_value() {
        let mut game = Truco::new(false, Crew::solo(4));
        game.table.vira = Some(Card(3, '♦'));
        game.table.hands[1] = vec![Card(4, '♣'), Card(3, '♠'), Card(2, '♦')];
        assert!(game.act(0, "raise"));
        assert!(game.phase == Phase::Offer(1));
        assert_eq!(game.level, 1);
        assert!(!game.act(0, "play/0"));
        assert!(game.act(0, "fold"));
        assert_eq!(game.score, [0, 3]);
    }

    #[test]
    fn mineiro_raises_stop_at_twelve_and_the_same_team_cannot_raise_twice() {
        let mut game = Truco::new(true, Crew::solo(4));
        assert_eq!(game.values(), [2, 4, 6, 10, 12]);
        game.table.hands[1] = vec![Card(3, '♣'), Card(2, '♣'), Card(7, '♣')];
        assert!(game.act(0, "raise"));
        assert_eq!(game.level, 1);
        assert!(!game.act(0, "raise"));
        game.phase = Phase::Offer(1);
        assert!(game.act(0, "raise"));
        assert_eq!(game.level, 3);
        game.phase = Phase::Offer(3);
        assert!(!game.act(0, "raise"));
        assert!(game.act(0, "accept"));
        assert_eq!(game.level, 4);
        assert!(!game.act(0, "raise"));
    }
}
