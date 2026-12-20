use super::*;

const LIMIT: usize = 15;

/// Pontos em meias unidades, inclusive para a comparação de empates.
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

pub(super) struct Seven {
    stock: Vec<Card>,
    player: Vec<Card>,
    bank: Vec<Card>,
    score: [usize; 2],
    result: Option<String>,
}

impl Seven {
    pub(super) fn new() -> Self {
        let mut stock = deck();
        Self {
            player: vec![stock.pop().unwrap()],
            bank: vec![stock.pop().unwrap()],
            stock,
            score: [0, 0],
            result: None,
        }
    }

    fn finish(&mut self) {
        let target = total(&self.player);
        if target <= LIMIT {
            while total(&self.bank) < target {
                self.bank.push(self.stock.pop().unwrap());
            }
        }
        let dealer = total(&self.bank);
        let (winner, result) = if target > LIMIT {
            (1, "Você passou de 7,5.")
        } else if dealer > LIMIT {
            (0, "A banca passou de 7,5. Você levou!")
        } else if target == dealer {
            (1, "Empate. Ponto da banca.")
        } else {
            (1, "A banca fez mais pontos.")
        };
        self.result = Some(result.into());
        self.score[winner] += 1;
    }

    pub(super) fn act(&mut self, action: &str) -> bool {
        if self.score.contains(&3) {
            return false;
        }
        match (self.result.is_some(), action) {
            (true, "next") => {
                *self = Self {
                    score: self.score,
                    ..Self::new()
                }
            }
            (false, "draw") => {
                self.player.push(self.stock.pop().unwrap());
                if total(&self.player) >= LIMIT {
                    self.finish();
                }
            }
            (false, "stand") => self.finish(),
            _ => return false,
        }
        true
    }

    pub(super) fn view(&self) -> Value {
        let over = self.score.contains(&3);
        let hidden = self.result.is_none();
        let (status, buttons) = if over {
            (
                if self.score[0] == 3 {
                    "Você venceu!"
                } else {
                    "A banca venceu"
                },
                vec![],
            )
        } else if hidden {
            (
                "Chegue perto de 7,5",
                vec![button("draw", "Comprar"), button("stand", "Parar")],
            )
        } else {
            ("Fim da mão", vec![button("next", "Próxima mão")])
        };
        let bank_title = if hidden {
            "Banca".into()
        } else {
            format!("Banca · {}", points(total(&self.bank)))
        };
        json!({
            "score": format!("Você {} × {} Banca", self.score[0], self.score[1]),
            "rules":"Vence quem fizer três pontos. No baralho de 40 cartas, ás vale 1, cartas de 2 a 7 valem o número indicado e J, Q e K valem meio ponto cada.\n\nCompre para chegar perto de 7,5. Se passar, a banca ganha a mão. Ao parar ou chegar a 7,5, a banca revela sua carta e compra até alcançar sua soma. Se ela passar de 7,5, o ponto é seu. Empates são da banca.",
            "status":status, "message":self.result.as_deref().unwrap_or("Compre uma carta ou pare."),
            "rows":[{"title":bank_title, "cards":display_cards(&self.bank, false, hidden)},
                {"title":format!("Sua soma · {}", points(total(&self.player))), "cards":[]}],
            "hand":display_cards(&self.player, false, false), "buttons":buttons, "over":over,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn limit_ends_automatically_and_the_bank_wins_a_tie() {
        let mut game = Seven::new();
        game.player = vec![Card(7, '♦')];
        game.bank = vec![Card(7, '♥')];
        game.stock = vec![Card(12, '♣'), Card(11, '♠')];
        assert_eq!(game.view()["rows"][0]["cards"][0]["face"], "?");
        assert!(game.act("draw"));
        assert_eq!(total(&game.player), LIMIT);
        assert_eq!(total(&game.bank), LIMIT);
        assert_eq!(game.score, [0, 1]);
        assert!(!game.act("draw"));
        assert_eq!(game.view()["rows"][0]["cards"][0]["face"], "7♥");
        assert!(game.act("next"));
        assert_eq!(game.score, [0, 1]);
    }

    #[test]
    fn only_bank_bust_scores_for_the_player() {
        let mut game = Seven::new();
        game.player = vec![Card(7, '♦')];
        game.bank = vec![Card(6, '♥')];
        game.stock = vec![Card(2, '♠')];
        assert!(game.act("stand"));
        assert_eq!(game.score, [1, 0]);
        game.result = None;
        game.stock = vec![Card(1, '♣')];
        assert!(game.act("draw"));
        assert_eq!(game.score, [1, 1]);
    }
}
