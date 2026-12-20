//! Jogos por pontos. Não têm referência à carteira, saldos ou recibos.
pub mod bluff;
mod party;
mod rummy;
mod tricks;

use godot::prelude::*;

fn random(max: usize) -> usize {
    assert!(max > 0);
    let limit = usize::MAX - usize::MAX % max;
    loop {
        let n = getrandom::u64().expect("OS random") as usize;
        if n < limit {
            return n % max;
        }
    }
}

fn shuffle<T>(items: &mut [T]) {
    for i in (1..items.len()).rev() {
        items.swap(i, random(i + 1));
    }
}

enum Match {
    Bluff(bluff::Game),
    Party(party::Party),
    Rummy(Box<rummy::Rummy>),
    Tricks(Box<tricks::Tricks>),
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct SocialMatch {
    game: Option<Match>,
}

#[godot_api]
impl SocialMatch {
    #[func]
    fn start(&mut self, id: GString) -> GString {
        self.game = Some(match id.to_string().as_str() {
            "dados_blefe" => Match::Bluff(bluff::Game::new(3)),
            game @ ("buraco" | "cacheta" | "pife") => {
                Match::Rummy(Box::new(rummy::Rummy::new(game)))
            }
            game @ ("truco_paulista" | "truco_mineiro" | "fodinha" | "sete_e_meio") => {
                Match::Tricks(Box::new(tricks::Tricks::new(game)))
            }
            game @ ("onde_esta_as" | "purrinha" | "batalha_dados" | "stop") => {
                Match::Party(party::Party::new(game))
            }
            _ => return GString::new(),
        });
        self.show()
    }

    #[func]
    fn play(&mut self, command: GString) -> GString {
        let action = command.to_string();
        let accepted = match &mut self.game {
            Some(Match::Bluff(game)) => game.local(&action),
            Some(Match::Party(game)) => game.act(&action),
            Some(Match::Rummy(game)) => game.act(&action),
            Some(Match::Tricks(game)) => game.act(&action),
            None => false,
        };
        if accepted {
            self.show()
        } else {
            GString::new()
        }
    }
}

impl SocialMatch {
    fn show(&self) -> GString {
        match &self.game {
            Some(Match::Bluff(game)) => super::json(game.view(0)),
            Some(Match::Party(game)) => super::json(game.view()),
            Some(Match::Rummy(game)) => super::json(game.view()),
            Some(Match::Tricks(game)) => super::json(game.view()),
            None => GString::new(),
        }
    }
}
