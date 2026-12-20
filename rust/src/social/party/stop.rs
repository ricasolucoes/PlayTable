use super::shuffle;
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

#[derive(Default)]
pub(super) struct Stop {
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

    pub(super) fn view(&self) -> Value {
        let stage = match self.step {
            Step::Setup => "setup",
            Step::Pass => "pass",
            Step::Write => "write",
            Step::Review => "review",
            Step::Result => "result",
        };
        let mut view = json!({
            "stage":stage, "round": self.round+1, "scores":self.scores,
            "finished": self.step == Step::Result && self.round+1 == ROUNDS,
        });
        if self.step == Step::Pass {
            view["player"] = json!(self.words.len());
        }
        if self.step == Step::Write || self.step == Step::Review {
            view["letter"] = json!(self.letters[self.round] as char);
        }
        if self.step == Step::Review {
            view["category"] = json!(self.category);
            view["answers"] = Value::Array(
                self.words
                    .iter()
                    .enumerate()
                    .map(|(i, words)| {
                        json!({"word":words[self.category], "eligible":self.eligible(i),
                    "points":self.points(i), "approved":self.approved[i]})
                    })
                    .collect(),
            );
        }
        if self.step == Step::Result {
            view["bonus"] = json!(self.bonus);
        }
        view
    }

    pub(super) fn act(&mut self, verb: &str, arg: &str, n: usize) -> bool {
        match (&self.step, verb) {
            (Step::Setup, "start") if (2..=6).contains(&n) => {
                self.scores = vec![0; n];
                self.bonus = vec![0; n];
                self.letters = LETTERS.to_vec();
                shuffle(&mut self.letters);
                self.step = Step::Pass;
            }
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
                self.words.push(words);
                if self.words.len() < self.scores.len() {
                    self.step = Step::Pass;
                } else {
                    self.review();
                }
            }
            (Step::Review, "toggle") if n < self.words.len() && self.eligible(n) => {
                self.approved[n] = !self.approved[n];
            }
            (Step::Review, "confirm") => {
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
                self.category = 0;
                self.bonus.fill(0);
                self.words.clear();
                self.step = Step::Pass;
            }
            _ => return false,
        }
        true
    }
}
