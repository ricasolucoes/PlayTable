use super::{Crew, Match, shuffle, verdict};
use serde_json::{Value, json};

const CATEGORIES: usize = 4;
const ROUNDS: usize = 3;
const LETTERS: &[u8] = b"ABCDEFGILMNOPRSTV";

#[derive(Default, PartialEq)]
enum Step {
    #[default]
    Setup,
    Pass,
    Write,
    Review,
    Result,
}

// Os acentos continuam na tela. Só a comparação ignora caixa, espaços e
// acentos, para não prejudicar quem usa um teclado diferente.
fn normalize(raw: &str) -> String {
    raw.to_uppercase()
        .chars()
        .filter(|c| c.is_alphabetic())
        .map(|c| match c {
            'À' | 'Á' | 'Â' | 'Ã' | 'Ä' => 'A',
            'È' | 'É' | 'Ê' | 'Ë' => 'E',
            'Ì' | 'Í' | 'Î' | 'Ï' => 'I',
            'Ò' | 'Ó' | 'Ô' | 'Õ' | 'Ö' => 'O',
            'Ù' | 'Ú' | 'Û' | 'Ü' => 'U',
            'Ç' => 'C',
            'Ñ' => 'N',
            other => other,
        })
        .collect()
}

/// No mesmo aparelho as pessoas escrevem uma de cada vez, passando o telefone.
/// Em rede (`apart`) todas escrevem juntas, cada uma no seu.
#[derive(Default)]
pub(super) struct Stop {
    apart: Option<Crew>,
    sent: Vec<bool>,
    step: Step,
    letters: Vec<u8>,
    round: usize,
    words: Vec<[String; CATEGORIES]>,
    scores: Vec<usize>,
    bonus: Vec<usize>,
    category: usize,
    approved: Vec<bool>,
}

impl Stop {
    pub(super) fn apart(people: Vec<String>) -> Self {
        let seats = people.len();
        let mut game = Self {
            apart: Some(Crew::table(people, seats)),
            ..Self::default()
        };
        game.begin(seats);
        game
    }

    fn begin(&mut self, seats: usize) {
        self.scores = vec![0; seats];
        self.bonus = vec![0; seats];
        self.letters = LETTERS.to_vec();
        shuffle(&mut self.letters);
        self.open_round();
    }

    fn open_round(&mut self) {
        self.category = 0;
        self.bonus.fill(0);
        self.words.clear();
        self.step = Step::Pass;
        if self.apart.is_some() {
            self.words = vec![Default::default(); self.scores.len()];
            self.sent = vec![false; self.scores.len()];
            self.step = Step::Write;
        }
    }

    /// Todos entregaram. Quem saiu fica com a folha em branco.
    fn collect(&mut self) {
        let Some(crew) = &self.apart else { return };
        if self.step == Step::Write && (0..crew.len()).all(|i| self.sent[i] || crew.bot(i)) {
            self.review();
        }
    }

    /// Quem confere as respostas em rede: uma pessoa só, para duas não
    /// marcarem a mesma palavra ao mesmo tempo.
    fn judges(&self, seat: usize) -> bool {
        self.apart.as_ref().is_none_or(|crew| crew.lead() == seat)
    }

    fn eligible(&self, player: usize) -> bool {
        let raw = &self.words[player][self.category];
        raw.starts_with(char::is_alphabetic)
            && normalize(raw).starts_with(self.letters[self.round] as char)
    }

    fn points(&self, player: usize) -> usize {
        if !self.approved[player] {
            return 0;
        }
        let key = normalize(&self.words[player][self.category]);
        if self.words.iter().enumerate().any(|(i, words)| {
            i != player && self.approved[i] && key == normalize(&words[self.category])
        }) {
            5
        } else {
            10
        }
    }

    fn review(&mut self) {
        self.step = Step::Review;
        self.approved = (0..self.words.len()).map(|i| self.eligible(i)).collect();
    }

    fn read(&self, me: usize) -> Value {
        let stage = match self.step {
            Step::Setup => "setup",
            Step::Pass => "pass",
            Step::Write => "write",
            Step::Review => "review",
            Step::Result => "result",
        };
        let seats = self.scores.len();
        let around: Vec<usize> = (0..seats).map(|i| (me + i) % seats).collect();
        let finished = self.step == Step::Result && self.round + 1 == ROUNDS;
        let mut view = json!({
            "stage":stage, "round": self.round+1, "finished": finished, "judge": self.judges(me),
            "scores": around.iter().map(|&i| self.scores[i]).collect::<Vec<_>>(),
        });
        if let Some(crew) = &self.apart {
            view["names"] = json!(crew.names(me));
            view["sent"] = json!(self.sent[me]);
            view["reviewer"] = json!(crew.from(crew.lead(), me));
        }
        if self.step == Step::Pass {
            view["player"] = json!(self.words.len());
        }
        if self.step == Step::Write || self.step == Step::Review {
            view["letter"] = json!(self.letters[self.round] as char);
        }
        if self.step == Step::Review {
            view["category"] = json!(self.category);
            view["answers"] = around
                .iter()
                .map(|&i| {
                    json!({"word":self.words[i][self.category], "eligible":self.eligible(i),
                    "points":self.points(i), "approved":self.approved[i]})
                })
                .collect();
        }
        if self.step == Step::Result {
            view["bonus"] = around.iter().map(|&i| self.bonus[i]).collect();
        }
        // No mesmo aparelho não há um lado para vencer.
        let best = self.scores.iter().max().copied().unwrap_or(0);
        let won = self.apart.is_some() && self.scores[me] == best;
        let tied = self.scores.iter().filter(|&&s| s == best).count() > 1;
        verdict(&mut view, finished, won, won && tied);
        view
    }
}

impl Match for Stop {
    fn view(&self, me: usize) -> Value {
        self.read(me)
    }

    fn vacate(&mut self, seat: usize) {
        if let Some(crew) = &mut self.apart {
            crew.leave(seat);
        }
        self.collect();
    }

    fn act(&mut self, seat: usize, action: &str) -> bool {
        let (verb, arg) = action.split_once('/').unwrap_or((action, ""));
        let n = arg.parse::<usize>().unwrap_or(usize::MAX);
        if self.apart.as_ref().is_some_and(|c| seat >= c.len() || c.bot(seat)) {
            return false;
        }
        match (&self.step, verb) {
            (Step::Setup, "start") if (2..=6).contains(&n) => self.begin(n),
            (Step::Pass, "ready") => self.step = Step::Write,
            (Step::Write, "send") if arg.len() <= 2048 => {
                let Ok(mut words) = serde_json::from_str::<[String; CATEGORIES]>(arg) else {
                    return false;
                };
                for word in &mut words {
                    *word = word
                        .trim()
                        .chars()
                        .filter(|c| !c.is_control())
                        .take(28)
                        .collect();
                }
                if self.apart.is_some() {
                    if self.sent[seat] {
                        return false;
                    }
                    self.words[seat] = words;
                    self.sent[seat] = true;
                    self.collect();
                    return true;
                }
                self.words.push(words);
                if self.words.len() < self.scores.len() {
                    self.step = Step::Pass;
                } else {
                    self.review();
                }
            }
            (Step::Review, "toggle") if n < self.words.len() && self.judges(seat) => {
                // A lista da tela começa em quem a lê.
                let i = (seat + n) % self.words.len();
                if !self.eligible(i) {
                    return false;
                }
                self.approved[i] = !self.approved[i];
            }
            (Step::Review, "confirm") if self.judges(seat) => {
                for i in 0..self.scores.len() {
                    self.bonus[i] += self.points(i);
                }
                self.category += 1;
                if self.category == CATEGORIES {
                    for (score, bonus) in self.scores.iter_mut().zip(self.bonus.iter()) {
                        *score += bonus;
                    }
                    self.step = Step::Result;
                } else {
                    self.review();
                }
            }
            (Step::Result, "next") if self.round + 1 < ROUNDS => {
                self.round += 1;
                self.open_round();
            }
            _ => return false,
        }
        true
    }
}
