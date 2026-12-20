use super::*;

const SIZES: [usize; 9] = [1, 2, 3, 4, 5, 4, 3, 2, 1];

#[derive(Clone, Copy, PartialEq, Eq)]
enum Phase {
    Guess,
    Play,
    EndTrick,
    EndHand,
    Over,
}

pub(super) struct Forecast {
    errors: [usize; 4],
    guesses: [Option<usize>; 4],
    won: [usize; 4],
    round: usize,
    phase: Phase,
    table: Table,
    message: String,
}

impl Forecast {
    pub(super) fn new() -> Self {
        Self {
            errors: [0; 4],
            guesses: [None; 4],
            won: [0; 4],
            round: 0,
            phase: Phase::Guess,
            table: Table::new(SIZES[0], 0, false),
            message: "Menos erros vence. Escolha seu palpite.".into(),
        }
    }

    fn legal_guess(&self, n: usize) -> bool {
        let size = SIZES[self.round];
        n <= size
            && (self.guesses.iter().flatten().count() < 3
                || self.guesses.iter().flatten().sum::<usize>() + n != size)
    }

    fn bots(&mut self) {
        while self.phase == Phase::Guess {
            let count = self.guesses.iter().flatten().count();
            if count == 4 {
                self.phase = Phase::Play;
                self.message = "Vazas ganhas / palpite de cada jogador.".into();
                break;
            }
            let seat = (self.table.leader + count) % 4;
            if seat == 0 {
                return;
            }
            let estimate = self.table.hands[seat]
                .iter()
                .filter(|c| c.strength(self.table.vira) >= 8)
                .count();
            self.guesses[seat] = (0..=SIZES[self.round])
                .filter(|&n| self.legal_guess(n))
                .min_by_key(|&n| n.abs_diff(estimate));
        }
        while self.phase == Phase::Play {
            if self.table.plays.len() == 4 {
                self.end_trick();
                break;
            }
            let seat = self.table.actor();
            if seat == 0 {
                break;
            }
            let t = &self.table;
            let needs_win = self.won[seat] < self.guesses[seat].unwrap();
            let top = t.plays.iter().map(|c| c.strength(t.vira)).max();
            let hand = &t.hands[seat];
            let power = |i: &usize| hand[*i].strength(t.vira);
            let options = 0..hand.len();
            // Quem já chegou à meta se livra da maior carta que não ganha.
            let index = match (needs_win, top) {
                (true, None) => options.clone().max_by_key(power),
                (true, Some(best)) => options
                    .clone()
                    .filter(|i| power(i) > best)
                    .min_by_key(power),
                (false, None) => None,
                (false, Some(best)) => options
                    .clone()
                    .filter(|i| power(i) <= best)
                    .max_by_key(power),
            }
            .or_else(|| options.min_by_key(power))
            .unwrap();
            self.table.play(index);
        }
    }

    fn end_trick(&mut self) {
        if let Some(seat) = self.table.winner(false) {
            self.won[seat] += 1;
            self.message = format!("Vaza de {}.", NAMES[seat]);
        } else {
            self.message = "Empate. Ninguém leva a vaza.".into();
        }
        if !self.table.hands[0].is_empty() {
            self.phase = Phase::EndTrick;
            return;
        }
        for i in 0..4 {
            self.errors[i] += self.won[i].abs_diff(self.guesses[i].unwrap());
        }
        self.message.push_str(&format!(
            " Seu erro nesta mão foi {}.",
            self.won[0].abs_diff(self.guesses[0].unwrap())
        ));
        self.phase = if self.round + 1 == SIZES.len() {
            Phase::Over
        } else {
            Phase::EndHand
        };
    }

    pub(super) fn act(&mut self, action: &str) -> bool {
        match self.phase {
            Phase::Guess => {
                let Some(guess) = choice(action, "guess/", SIZES[self.round] + 1) else {
                    return false;
                };
                if !self.legal_guess(guess) {
                    return false;
                }
                self.guesses[0] = Some(guess);
            }
            Phase::Play => {
                let Some(index) = choice(action, "play/", self.table.hands[0].len()) else {
                    return false;
                };
                self.table.play(index);
            }
            Phase::EndTrick if action == "next" => {
                self.table.next(self.table.winner(false));
                self.phase = Phase::Play;
            }
            Phase::EndHand if action == "next" => {
                self.round += 1;
                self.table = Table::new(SIZES[self.round], self.round % 4, false);
                self.phase = Phase::Guess;
                self.won = [0; 4];
                self.guesses = [None; 4];
                self.message = "Escolha seu palpite.".into();
            }
            _ => return false,
        }
        self.bots();
        true
    }

    pub(super) fn view(&self) -> Value {
        let mut rows = self.table.rows();
        let tally = (0..4)
            .map(|seat| {
                let prediction = self.guesses[seat]
                    .map(|n| n.to_string())
                    .unwrap_or("–".to_owned());
                format!("{} {}/{prediction}", NAMES[seat], self.won[seat])
            })
            .collect::<Vec<_>>()
            .join(" · ");
        rows.push(json!({"title":tally, "cards":[]}));
        let size = SIZES[self.round];
        let mut buttons = Vec::new();
        let mut message = self.message.clone();
        let status = match self.phase {
            Phase::Guess => {
                for n in 0..=size {
                    if self.legal_guess(n) {
                        buttons.push(button(&format!("guess/{n}"), &n.to_string()));
                    } else {
                        message = format!("Último a falar. O palpite {n} fecharia a soma.");
                    }
                }
                "Quantas vazas vai ganhar?".into()
            }
            Phase::Play => format!(
                "Vaza {} de {size} · Sua vez",
                size + 1 - self.table.hands[0].len()
            ),
            Phase::EndTrick => {
                buttons.push(button("next", "Próxima vaza"));
                "Fim da vaza".into()
            }
            Phase::EndHand => {
                buttons.push(button("next", "Próxima mão"));
                "Fim da mão".into()
            }
            Phase::Over => {
                let best = self.errors.iter().min().unwrap();
                let winners = (0..4)
                    .filter(|&seat| self.errors[seat] == *best)
                    .map(|seat| NAMES[seat])
                    .collect::<Vec<_>>()
                    .join(", ");
                format!("Menos erros · {winners}")
            }
        };
        let score = (0..4)
            .map(|i| format!("{} {}", NAMES[i], self.errors[i]))
            .collect::<Vec<_>>()
            .join(" · ");
        json!({
            "score":format!("Erros · {score}"), "status":format!("Mão {}/9 · {status}", self.round + 1),
            "rules":"Preveja quantas vazas vai ganhar. Jogue uma carta por vaza, sem obrigação de seguir naipe. O último palpite não pode completar a soma das vazas da mão.\n\nA força cresce na ordem 4, 5, 6, 7, Q, J, K, A, 2, 3. A próxima depois da vira é a manilha (após 3 vem 4). Entre manilhas vale ♣ acima de ♥, ♠ e ♦. A maior carta leva a vaza e abre a próxima. Empate na maior anula a vaza e mantém a saída.\n\nVazas ganhas / palpite aparecem na mesa. A diferença entre os dois soma erros. As mãos vão de uma carta a cinco e voltam a uma. Quem acumular menos erros vence.",
            "rows":rows, "message":message,
            "hand":display_cards(&self.table.hands[0], self.phase == Phase::Play, false),
            "buttons":buttons, "over":self.phase == Phase::Over,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn last_guess_cannot_complete_total() {
        let mut game = Forecast::new();
        game.round = 1;
        game.table = Table::new(2, 1, false);
        game.guesses = [None, Some(1), Some(0), Some(0)];
        assert!(!game.act("guess/1"));
        assert!(!game.act("guess/3"));
        assert!(game.act("guess/2"));
        assert!(game.phase == Phase::Play);
        assert_eq!(game.table.actor(), 0);
        assert_eq!(game.table.plays.len(), 3);
    }

    #[test]
    fn difference_counts_even_when_nobody_wins() {
        let mut game = Forecast::new();
        game.guesses = [Some(1), Some(0), Some(0), Some(1)];
        game.table.hands = Default::default();
        game.table.vira = Some(Card(4, '♣'));
        game.table.plays = SUITS.map(|s| Card(3, s)).to_vec();
        game.end_trick();
        assert_eq!(game.errors, [1, 0, 0, 1]);
        assert_eq!(game.won, [0; 4]);
        assert!(game.phase == Phase::EndHand);
    }
}
