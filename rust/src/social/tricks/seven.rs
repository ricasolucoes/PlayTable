use super::*;

const LIMIT: usize = 15;
const GOAL: usize = 3;

fn total(cards: &[Card]) -> usize {
    cards
        .iter()
        .map(|card| {
            if card.0 >= 11 {
                1
            } else {
                usize::from(card.0) * 2
            }
        })
        .sum()
}

fn points(n: usize) -> String {
    format!("{}{}", n / 2, if n % 2 == 1 { ",5" } else { "" })
}

/// Cada pessoa joga a própria mão contra a mesma banca, uma de cada vez.
pub(super) struct Seven {
    crew: Crew,
    stock: Vec<Card>,
    hands: Vec<Vec<Card>>,
    bank: Vec<Card>,
    /// Pontos de cada cadeira e os que a banca fez contra ela.
    score: Vec<[usize; 2]>,
    /// Quem pede carta agora. No fim da mão passa da última cadeira.
    turn: usize,
}

impl Seven {
    pub(super) fn new(crew: Crew) -> Self {
        let score = vec![[0, 0]; crew.len()];
        let mut game = Self {
            crew,
            stock: vec![],
            hands: vec![],
            bank: vec![],
            score,
            turn: 0,
        };
        game.deal();
        game
    }

    fn deal(&mut self) {
        self.stock = deck();
        self.hands = (0..self.crew.len())
            .map(|_| vec![self.stock.pop().unwrap()])
            .collect();
        self.bank = vec![self.stock.pop().unwrap()];
        self.turn = 0;
        self.bots();
    }

    fn revealed(&self) -> bool {
        self.turn == self.hands.len()
    }

    fn over(&self) -> bool {
        if self.crew.len() == 1 {
            self.score[0].contains(&GOAL)
        } else {
            self.revealed() && self.score.iter().any(|s| s[0] >= GOAL)
        }
    }

    fn draw(&mut self) {
        let hand = &mut self.hands[self.turn];
        hand.push(self.stock.pop().unwrap());
        if total(hand) >= LIMIT {
            self.pass();
        }
    }

    fn pass(&mut self) {
        self.turn += 1;
        if self.revealed() {
            self.finish();
        }
    }

    fn finish(&mut self) {
        // Com uma pessoa só isto é a regra de sempre: a banca persegue a soma
        // dela. Com mais gente, persegue a maior que ainda está no jogo.
        let sums: Vec<_> = self.hands.iter().map(|h| total(h)).collect();
        if let Some(&best) = sums.iter().filter(|&&n| n <= LIMIT).max() {
            while total(&self.bank) < best {
                self.bank.push(self.stock.pop().unwrap());
            }
        }
        for (score, sum) in self.score.iter_mut().zip(sums) {
            score[usize::from(!beats(sum, total(&self.bank)))] += 1;
        }
    }

    fn bots(&mut self) {
        while !self.revealed() && self.crew.bot(self.turn) {
            if total(&self.hands[self.turn]) < 11 {
                self.draw();
            } else {
                self.pass();
            }
        }
    }
}

fn beats(sum: usize, bank: usize) -> bool {
    sum <= LIMIT && (bank > LIMIT || sum > bank)
}

impl Match for Seven {
    fn act(&mut self, seat: usize, action: &str) -> bool {
        if seat >= self.crew.len() || self.crew.bot(seat) || self.over() {
            return false;
        }
        match action {
            "next" if self.revealed() => self.deal(),
            "draw" if seat == self.turn => self.draw(),
            "stand" if seat == self.turn => self.pass(),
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
        let (over, revealed) = (self.over(), self.revealed());
        let solo = self.crew.len() == 1;
        let bank = total(&self.bank);
        let best = self.score.iter().map(|s| s[0]).max().unwrap();
        let won = self.score[me][0] == if solo { GOAL } else { best };
        let tied = !solo && self.score.iter().filter(|s| s[0] == best).count() > 1;
        let (status, buttons) = if over && solo {
            let end = if won { "Você venceu!" } else { "A banca venceu" };
            (end.to_owned(), vec![])
        } else if over {
            let winners: Vec<_> = self
                .crew
                .around(me)
                .filter(|&s| self.score[s][0] == best)
                .map(|s| self.crew.name(s, me))
                .collect();
            (format!("Fim da partida · {}", winners.join(", ")), vec![])
        } else if revealed {
            ("Fim da mão".into(), vec![button("next", "Próxima mão")])
        } else if self.turn == me {
            (
                "Chegue perto de 7,5".into(),
                vec![button("draw", "Comprar"), button("stand", "Parar")],
            )
        } else {
            (format!("Vez de {}", self.crew.name(self.turn, me)), vec![])
        };
        let mine = total(&self.hands[me]);
        let message = if !revealed {
            "Compre uma carta ou pare."
        } else if mine > LIMIT {
            "Você passou de 7,5."
        } else if bank > LIMIT {
            "A banca passou de 7,5. Você levou!"
        } else if mine == bank {
            "Empate. Ponto da banca."
        } else if beats(mine, bank) {
            "Você fez mais pontos que a banca."
        } else {
            "A banca fez mais pontos."
        };
        let bank_title = if revealed {
            format!("Banca · {}", points(bank))
        } else {
            "Banca".into()
        };
        let mut rows =
            vec![json!({"title":bank_title, "cards":display_cards(&self.bank, false, !revealed)})];
        for seat in self.crew.around(me).skip(1) {
            let title = format!(
                "{} · {}",
                self.crew.name(seat, me),
                points(total(&self.hands[seat]))
            );
            rows.push(json!({"title":title, "cards":display_cards(&self.hands[seat], false, false)}));
        }
        rows.push(json!({"title":format!("Sua soma · {}", points(mine)), "cards":[]}));
        let score = if solo {
            format!("Você {} × {} Banca", self.score[0][0], self.score[0][1])
        } else {
            self.crew
                .around(me)
                .map(|s| format!("{} {}", self.crew.name(s, me), self.score[s][0]))
                .collect::<Vec<_>>()
                .join(" · ")
        };
        let rules = if solo {
            "Vence quem fizer três pontos. No baralho de 40 cartas, ás vale 1, cartas de 2 a 7 valem o número indicado e J, Q e K valem meio ponto cada.\n\nCompre para chegar perto de 7,5. Se passar, a banca ganha a mão. Ao parar ou chegar a 7,5, a banca revela sua carta e compra até alcançar sua soma. Se ela passar de 7,5, o ponto é seu. Empates são da banca."
        } else {
            "Cada pessoa joga contra a banca. Vence quem fizer três pontos primeiro. Se mais de uma chegar na mesma mão, vale a maior pontuação. No baralho de 40 cartas, ás vale 1, cartas de 2 a 7 valem o número indicado e J, Q e K valem meio ponto cada.\n\nNa sua vez, compre para chegar perto de 7,5 ou pare. Se passar, você perde a mão. No fim a banca revela sua carta e compra até alcançar a maior soma da mesa. Se ela passar de 7,5, pontua quem não passou. Empates são da banca."
        };
        let turn = (!revealed).then(|| self.crew.from(self.turn, me));
        let mut view = json!({
            "names": self.crew.names(me), "turn": turn, "score": score, "rules": rules,
            "status":status, "message":message, "rows":rows,
            "hand":display_cards(&self.hands[me], false, false), "buttons":buttons, "over":over,
        });
        verdict(&mut view, over, won, won && tied);
        view
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn limit_ends_automatically_and_the_bank_wins_a_tie() {
        let mut game = Seven::new(Crew::solo(1));
        game.hands[0] = vec![Card(7, '♦')];
        game.bank = vec![Card(7, '♥')];
        game.stock = vec![Card(12, '♣'), Card(11, '♠')];
        assert_eq!(game.view(0)["rows"][0]["cards"][0]["face"], "?");
        assert!(game.act(0, "draw"));
        assert_eq!(total(&game.hands[0]), LIMIT);
        assert_eq!(total(&game.bank), LIMIT);
        assert_eq!(game.score, [[0, 1]]);
        assert!(!game.act(0, "draw"));
        assert_eq!(game.view(0)["rows"][0]["cards"][0]["face"], "7♥");
        assert!(game.act(0, "next"));
        assert_eq!(game.score, [[0, 1]]);
    }

    #[test]
    fn only_bank_bust_scores_for_the_player() {
        let mut game = Seven::new(Crew::solo(1));
        game.hands[0] = vec![Card(7, '♦')];
        game.bank = vec![Card(6, '♥')];
        game.stock = vec![Card(2, '♠')];
        assert!(game.act(0, "stand"));
        assert_eq!(game.score, [[1, 0]]);
        game.turn = 0;
        game.stock = vec![Card(1, '♣')];
        assert!(game.act(0, "draw"));
        assert_eq!(game.score, [[1, 1]]);
    }

    #[test]
    fn everyone_plays_in_turn_against_the_same_bank() {
        let people = vec!["Ana".into(), "Bento".into(), "Caio".into()];
        let mut game = Seven::new(Crew::table(people, 3));
        game.hands = vec![
            vec![Card(7, '♦')],
            vec![Card(5, '♦')],
            vec![Card(6, '♦'), Card(3, '♦')],
        ];
        game.bank = vec![Card(4, '♥')];
        game.stock = vec![Card(2, '♠'), Card(4, '♠')];
        assert!(!game.act(1, "stand"));
        assert!(game.act(0, "stand"));
        assert!(game.act(1, "stand"));
        assert_eq!(game.view(0)["status"], "Vez de Caio");
        assert!(game.act(2, "stand"));
        // A banca persegue 7 e passa: pontuam os dois que não passaram.
        assert_eq!(total(&game.bank), 16);
        assert_eq!(game.score, [[1, 0], [1, 0], [0, 1]]);
    }
}
