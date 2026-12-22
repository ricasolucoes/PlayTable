//! Buraco aberto. O morto, as sequências e o direito de bater pertencem à
//! dupla. Uma sequência é reavaliada por inteiro quando recebe um encaixe.
use super::{Card, Phase, Rummy, Value, button, row};

#[derive(Default)]
pub(super) struct Team {
    pub(super) dead: Vec<Card>,
    runs: Vec<Run>,
}

struct Run {
    cards: Vec<Card>,
    dirty: bool,
}

pub(super) struct Play {
    taken: Vec<Card>,
    run: Run,
    target: Option<usize>,
}

fn points(c: Card) -> i32 {
    match c.rank() {
        1 => 15,
        3..=7 => 5,
        _ => 10,
    }
}

impl Run {
    fn new(cards: &[Card]) -> Option<Self> {
        if !(3..=14).contains(&cards.len()) {
            return None;
        }
        // 2 do próprio naipe na posição natural não suja a canastra.
        Self::arrange(cards, None).or_else(|| {
            cards
                .iter()
                .filter(|c| c.rank() == 2)
                .find_map(|&c| Self::arrange(cards, Some(c)))
        })
    }

    fn arrange(cards: &[Card], wild: Option<Card>) -> Option<Self> {
        let suit = cards.iter().find(|&&c| Some(c) != wild)?.suit();
        let mut slots = [None; 15];
        for &c in cards {
            if Some(c) == wild {
                continue;
            }
            if c.suit() != suit {
                return None;
            }
            let mut slot = c.rank() as usize;
            if slot == 1 && slots[1].is_some() {
                slot = 14;
            }
            if slots[slot].replace(c).is_some() {
                return None;
            }
        }
        for start in 1..=15 - cards.len() {
            if start == 2 && slots[14].is_none() {
                slots[14] = slots[1].take();
            }
            let slice = &slots[start..start + cards.len()];
            if slice.iter().filter(|c| c.is_none()).count() == usize::from(wild.is_some()) {
                return Some(Self {
                    cards: slice.iter().map(|c| c.or(wild).unwrap()).collect(),
                    dirty: wild.is_some(),
                });
            }
        }
        None
    }

    fn clean_canasta(&self) -> bool {
        self.cards.len() >= 7 && !self.dirty
    }

    fn points(&self) -> i32 {
        let bonus = if self.clean_canasta() {
            200
        } else if self.cards.len() >= 7 {
            100
        } else {
            0
        };
        bonus + self.cards.iter().copied().map(points).sum::<i32>()
    }
}

impl Team {
    pub(super) fn can_empty(&self) -> bool {
        !self.dead.is_empty() || self.runs.iter().any(Run::clean_canasta)
    }
}

impl Rummy {
    pub(super) fn pick_dead(&mut self, player: usize) -> bool {
        let dead = &mut self.duos[player % 2].dead;
        if dead.is_empty() {
            return false;
        }
        self.hands[player].append(dead);
        self.tell(player, "pegou o morto.");
        true
    }

    /// A entrada vem da seleção validada da mão ou das combinações da IA.
    /// Não deixe a dupla presa sem um descarte legal depois de baixar.
    pub(super) fn play_for(
        &self,
        player: usize,
        taken: &[Card],
        target: Option<usize>,
    ) -> Option<Play> {
        if taken.is_empty() {
            return None;
        }
        let team = &self.duos[player % 2];
        let hand = &self.hands[player];
        let left = hand.len().checked_sub(taken.len())?;
        if left == 0 && team.dead.is_empty() {
            return None;
        }
        if left == 1
            && self
                .blocked
                .is_some_and(|c| hand.contains(&c) && !taken.contains(&c))
        {
            return None;
        }
        let run = if let Some(i) = target {
            let mut cards = team.runs.get(i)?.cards.clone();
            cards.extend(taken);
            Run::new(&cards)?
        } else {
            Run::new(taken)?
        };
        if left == 1
            && team.dead.is_empty()
            && !run.clean_canasta()
            && !team
                .runs
                .iter()
                .enumerate()
                .any(|(i, r)| Some(i) != target && r.clean_canasta())
        {
            return None;
        }
        Some(Play {
            taken: taken.to_vec(),
            target,
            run,
        })
    }

    pub(super) fn lay(&mut self, player: usize, play: Play) {
        self.hands[player].retain(|c| !play.taken.contains(c));
        let runs = &mut self.duos[player % 2].runs;
        if let Some(i) = play.target {
            runs[i] = play.run;
        } else {
            runs.push(play.run);
        }
        if self.hands[player].is_empty() {
            self.pick_dead(player);
        }
    }

    fn best_play(&self, player: usize) -> Option<Play> {
        let hand = &self.hands[player];
        let runs = &self.duos[player % 2].runs;
        let mut best = None;
        let mut priority = 0;
        // Dar preferência à canastra limpa. Não sujar uma sequência limpa
        // já baixada por mera conveniência.
        for (i, run) in runs.iter().enumerate() {
            for &c in hand {
                if let Some(p) = self.play_for(player, &[c], Some(i)) {
                    if p.run.dirty && !run.dirty {
                        continue;
                    }
                    let value = p.run.points() - run.points() + 10;
                    if value > priority {
                        priority = value;
                        best = Some(p);
                    }
                }
            }
        }
        // Sequências longas podem ser completadas nos próximos encaixes.
        for (i, &a) in hand.iter().enumerate() {
            for (j, &b) in hand.iter().enumerate().skip(i + 1) {
                if a.suit() != b.suit() && a.rank() != 2 && b.rank() != 2 {
                    continue;
                }
                for &c in &hand[j + 1..] {
                    if let Some(p) = self.play_for(player, &[a, b, c], None) {
                        let value = p.run.points() - if p.run.dirty { 10 } else { 0 };
                        if value > priority {
                            priority = value;
                            best = Some(p);
                        }
                    }
                }
            }
        }
        best
    }

    fn loose_card(&self, player: usize) -> Card {
        let hand = &self.hands[player];
        hand.iter()
            .copied()
            .filter(|&c| self.can_discard(player, c))
            .min_by_key(|&c| {
                if c.rank() == 2 {
                    return 1000;
                }
                let links = hand
                    .iter()
                    .filter(|o| {
                        o.suit() == c.suit()
                            && matches!(o.rank().abs_diff(c.rank()), 1 | 2 | 11 | 12)
                    })
                    .count();
                links as i32 * 20 - points(c)
            })
            .expect("a legal discard must remain after every play")
    }

    pub(super) fn buraco_draw(&mut self, player: usize) {
        // Só recolher o lixo quando resultar em jogo imediato.
        let mut open = false;
        if !self.pile.is_empty() && self.pile.len() <= 8 {
            let old_len = self.hands[player].len();
            self.hands[player].extend(&self.pile);
            self.blocked = (self.pile.len() == 1).then_some(self.pile[0]);
            open = self
                .best_play(player)
                .is_some_and(|p| p.taken.iter().any(|c| self.pile.contains(c)));
            self.hands[player].truncate(old_len);
        }
        self.draw(player, open);
    }

    /// Baixa tudo o que puder e escolhe o descarte.
    pub(super) fn buraco_play(&mut self, player: usize) -> Card {
        while let Some(play) = self.best_play(player) {
            self.lay(player, play);
        }
        self.loose_card(player)
    }

    pub(super) fn buraco_hint(&self, player: usize) -> Vec<Card> {
        self.best_play(player)
            .map(|p| p.taken)
            .unwrap_or_else(|| vec![self.loose_card(player)])
    }

    fn team_score(&self, i: usize) -> i32 {
        let team = &self.duos[i];
        let melds: i32 = team.runs.iter().map(Run::points).sum();
        let debt: i32 = self.hands[i]
            .iter()
            .chain(&self.hands[i + 2])
            .copied()
            .map(points)
            .sum();
        melds - debt - if team.dead.is_empty() { 0 } else { 100 }
    }

    pub(super) fn finish_buraco(&mut self, player: Option<usize>) {
        let mut scores = [self.team_score(0), self.team_score(1)];
        if let Some(p) = player {
            scores[p % 2] += 100;
            self.tell(p, "bateu (+100).");
        }
        self.winner = player;
        self.finals = Some(scores);
        self.phase = Phase::Over;
    }

    /// A frase do fim da mão, para quem lê.
    pub(super) fn ending(&self, me: usize) -> String {
        let Some(scores) = self.finals else {
            return self.read(&self.result, me);
        };
        let (ours, theirs) = (scores[me % 2], scores[1 - me % 2]);
        let end = match ours.cmp(&theirs) {
            std::cmp::Ordering::Greater => "Sua dupla venceu!",
            std::cmp::Ordering::Less => "{r} venceram.",
            std::cmp::Ordering::Equal => "Empate!",
        };
        let stock = if self.winner.is_none() {
            "Monte esgotado. "
        } else {
            ""
        };
        self.read(&format!("{stock}{end}  {ours} × {theirs}"), me)
    }

    pub(super) fn buraco_score(&self, me: usize) -> String {
        let line = |i: usize| {
            let mate = (i + 2) % 4;
            let t = &self.duos[i % 2];
            let pts: i32 = t.runs.iter().map(Run::points).sum();
            let dead = if t.dead.is_empty() {
                "morto pego"
            } else {
                "sem morto"
            };
            format!(
                "{} ({}) + {} ({}) • {pts} baixados • {dead}",
                self.crew.name(i, me),
                self.hands[i].len(),
                self.crew.name(mate, me),
                self.hands[mate].len()
            )
        };
        format!("{}\n{}", line(me), line((me + 1) % 4))
    }

    pub(super) fn buraco_rows(&self, me: usize, rows: &mut Vec<Value>) {
        for (t, name) in ["Nós", "Rivais"].iter().enumerate() {
            for (i, run) in self.duos[(me + t) % 2].runs.iter().enumerate() {
                let info = if run.clean_canasta() {
                    "limpa +200"
                } else if run.cards.len() >= 7 {
                    "suja +100"
                } else if run.dirty {
                    "com curinga"
                } else {
                    "natural"
                };
                let mut entry = row(&format!("{name} {} • {info}", i + 1), &run.cards);
                if t == 0 && self.turn == me {
                    entry["drop_action"] = Value::String(format!("add:{i}"));
                }
                rows.push(entry);
            }
        }
    }

    pub(super) fn buraco_actions(&self, me: usize, buttons: &mut Vec<Value>) {
        let selected = self.selected(me);
        if self.play_for(me, selected, None).is_some() {
            buttons.push(button("Baixar", "lay"));
        }
        for i in 0..self.duos[me % 2].runs.len() {
            if self.play_for(me, selected, Some(i)).is_some() {
                buttons.push(button(&format!("Encaixar {}", i + 1), &format!("add:{i}")));
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::{Crew, Match};
    use super::super::tests::touch;
    use super::*;

    #[test]
    fn natural_two_is_clean_and_a_substitute_is_dirty() {
        let clean = Run::new(&[
            Card(6),
            Card(0),
            Card(1),
            Card(2),
            Card(3),
            Card(4),
            Card(5),
        ])
        .unwrap();
        assert_eq!(clean.cards, (0..7).map(Card).collect::<Vec<_>>());
        assert!(clean.clean_canasta());
        assert_eq!(clean.points(), 250);
        let dirty = Run::new(&[
            Card(6),
            Card(0),
            Card(1),
            Card(14),
            Card(3),
            Card(4),
            Card(5),
        ])
        .unwrap();
        assert!(dirty.dirty);
        assert_eq!(dirty.points(), 155);
        assert!(!dirty.clean_canasta());
        assert!(Run::new(&[Card(1), Card(14), Card(27)]).is_none());
    }

    #[test]
    fn ace_ends_a_run_but_never_wraps_and_natural_values_cannot_repeat() {
        assert!(Run::new(&[Card(0), Card(11), Card(12)]).is_some());
        assert!(Run::new(&[Card(12), Card(0), Card(2)]).is_none());
        assert!(Run::new(&[Card(3), Card(4), Card(56)]).is_none());
        assert!(Run::new(&[Card(3), Card(4), Card(18)]).is_none());
    }

    #[test]
    fn team_shares_dead_pile_and_score_including_bonus_and_debt() {
        let mut g = Rummy::new("buraco", Crew::solo(4));
        g.hands[0] = (0..7).map(Card).collect();
        g.hands[1] = vec![Card(28)];
        g.hands[2] = vec![Card(7), Card(10)];
        g.hands[3] = vec![Card(48)];
        g.duos[0].dead = vec![Card(13), Card(24)];
        let play = g.play_for(0, &g.hands[0], None).unwrap();
        g.lay(0, play);
        assert_eq!(g.view(0)["rows"][1]["drop_action"], "add:0");
        assert_eq!(g.hands[0], [Card(13), Card(24)]);
        assert!(g.duos[0].dead.is_empty());
        let extension = g.play_for(2, &[Card(7)], Some(0)).unwrap();
        g.lay(2, extension);
        g.discard(2, Card(10));
        assert_eq!(g.phase, Phase::Over);
        assert_eq!(g.team_score(0), 260 - 25);
        assert_eq!(g.team_score(1), -100 - 5 - 10);
        assert!(g.ending(0).contains("335 × -115"));
        assert!(g.ending(1).contains("-115 × 335"));
    }

    #[test]
    fn indirect_dead_ends_turn_and_team_needs_clean_canasta_to_finish() {
        let mut g = Rummy::new("buraco", Crew::solo(4));
        let dead = g.duos[0].dead.clone();
        g.hands[0] = vec![Card(1)];
        g.discard(0, Card(1));
        assert_eq!(g.phase, Phase::Draw);
        assert!(g.duos[0].dead.is_empty());
        assert_eq!(g.hands[0].len(), 11);
        assert!(dead.iter().all(|c| g.hands[0].contains(c)));
        g.hands[2] = vec![Card(2), Card(3), Card(4), Card(5)];
        assert!(g.play_for(2, &[Card(2), Card(3), Card(4)], None).is_none());
        g.hands[2] = vec![Card(8)];
        assert!(!g.can_discard(2, Card(8)));
    }

    #[test]
    fn picking_trash_cannot_leave_a_forbidden_last_discard() {
        let mut g = Rummy::new("buraco", Crew::solo(4));
        g.hands[0] = vec![Card(2), Card(3), Card(4)];
        g.pile = vec![Card(12)];
        assert!(touch(&mut g, "take"));
        assert!(g.play_for(0, &[Card(2), Card(3), Card(4)], None).is_none());
        assert!(!g.can_discard(0, Card(12)));
        assert!(g.can_discard(0, Card(2)));
    }
}
