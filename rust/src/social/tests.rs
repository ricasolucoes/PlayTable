//! A partida em rede inteira, sem rede: vários aparelhos com a mesma semente
//! recebem as mesmas ações e têm de ver a mesma mesa.
use super::*;

const NETWORKED: [&str; 11] = [
    "dados_blefe",
    "buraco",
    "cacheta",
    "pife",
    "truco_paulista",
    "truco_mineiro",
    "fodinha",
    "sete_e_meio",
    "purrinha",
    "batalha_dados",
    "stop",
];

struct Phone {
    game: Box<dyn Match>,
    shared: u64,
}

impl Phone {
    fn new(id: &str, seed: u64, people: usize) -> Self {
        SHARED.set(Some(seed));
        let names = (0..people).map(|i| format!("P{i}")).collect();
        let game = deal(id, Some(names)).unwrap();
        Self {
            game,
            shared: SHARED.replace(None).unwrap(),
        }
    }

    fn run<T>(&mut self, f: impl FnOnce(&mut dyn Match) -> T) -> T {
        SHARED.set(Some(self.shared));
        let out = f(self.game.as_mut());
        self.shared = SHARED.replace(None).unwrap();
        out
    }
}

/// As ações que a tela ofereceria a esta pessoa agora.
fn offers(id: &str, view: &Value) -> Vec<String> {
    let mut all: Vec<String> = vec![];
    for list in ["buttons", "hand"] {
        for entry in view[list].as_array().into_iter().flatten() {
            if let Some(action) = entry["action"].as_str() {
                all.push(action.into());
            }
        }
    }
    let list = |v: &Value| -> Vec<u64> {
        v.as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_u64)
            .collect()
    };
    match id {
        "purrinha" => {
            if view["revealed"] == true && view["finished"] == false {
                all.push("next".into());
            } else if view["own"].is_null() {
                all.extend((0..=view["left"][0].as_u64().unwrap()).map(|n| format!("hide/{n}")));
            } else if view["turn"] == 0 {
                all.extend((0..=9).map(|n| format!("guess/{n}")));
            }
        }
        "batalha_dados" => {
            if !view["picks"].is_null() {
                all.push("next".into());
            } else if view["pick"].is_null() {
                all.extend(list(&view["available"][0]).iter().map(|n| format!("choose/{n}")));
            }
        }
        "stop" => match view["stage"].as_str().unwrap() {
            "write" if view["sent"] == false => {
                all.push(r#"send/["Ana","Bola","Casa","Dado"]"#.into());
            }
            "review" if view["judge"] == true => all.extend(["confirm".into(), "toggle/1".into()]),
            "result" => all.push("next".into()),
            _ => {}
        },
        "dados_blefe" => {
            if view["result"].is_array() {
                all.push("next".into());
            } else if view["turn"] == view["me"] {
                let (n, f) = (view["bid"][0].as_u64().unwrap_or(0), view["bid"][1].as_u64().unwrap_or(6));
                all.push(if f < 6 { format!("bid/{n}/{}", f + 1) } else { format!("bid/{}/1", n + 1) });
                all.push("doubt".into());
            } else {
                all.push("bot".into());
            }
        }
        _ => {}
    }
    all.retain(|a| a != "sort" && a != "clear" && !a.starts_with("card:"));
    all
}

/// Sem as marcas da tela de cada um, que não fazem parte da partida.
fn without_desk(mut view: Value) -> Value {
    if view["counts"].is_array() {
        view["buttons"] = Value::Null;
        view["status"] = Value::Null;
        for card in view["hand"].as_array_mut().unwrap() {
            card["selected"] = Value::Null;
        }
    }
    view
}

fn over(view: &Value) -> bool {
    view["over"] == true || view["finished"] == true
}

/// Joga até o fim escolhendo ao acaso entre o que a tela oferece. `quits` é
/// a ação em que a última pessoa sai.
fn play_out(id: &str, seed: u64, people: usize, quits: usize) {
    let mut phones: Vec<_> = (0..people).map(|_| Phone::new(id, seed, people)).collect();
    let mut dice = seed ^ 0xabc;
    let mut gone = None;
    for step in 0..6000 {
        if step == quits && people > 1 {
            gone = Some(people - 1);
            for phone in &mut phones {
                phone.run(|g| g.vacate(people - 1));
            }
        }
        let views: Vec<Value> = (0..people).map(|me| phones[me].game.view(me)).collect();
        // Cada cadeira vista por qualquer aparelho é a mesma. Todas contra
        // todas a cada poucos passos, e sempre no fim.
        let deep = step % 16 == 0 || over(&views[0]);
        for (i, phone) in phones.iter().enumerate() {
            for (seat, view) in views.iter().enumerate() {
                if !deep && seat != (step + i) % people {
                    continue;
                }
                let theirs = without_desk(phone.game.view(seat));
                assert_eq!(theirs, without_desk(view.clone()), "{id} passo {step} cadeira {seat}");
            }
        }
        for view in &views {
            assert_eq!(view["names"].as_array().map(|n| n.len() >= people), Some(true), "{id}");
            assert_eq!(view["won"].is_null(), !over(view), "{id}: {view}");
        }
        if over(&views[0]) {
            let winners = views.iter().filter(|v| v["won"] == true).count();
            let draws = views.iter().filter(|v| v["draw"] == true).count();
            assert!(winners == 0 || draws == 0, "{id}: vitória e empate juntos");
            return;
        }
        let mut choices = vec![];
        for (seat, view) in views.iter().enumerate() {
            if gone != Some(seat) {
                choices.extend(offers(id, view).into_iter().map(|a| (seat, a)));
            }
        }
        assert!(!choices.is_empty(), "{id} passo {step}: ninguém pode jogar\n{}", views[0]);
        let (seat, touch) = &choices[split_mix(&mut dice) as usize % choices.len()];
        let action = match phones[*seat].run(|g| g.intent(*seat, touch)) {
            Intent::Act(action) => action,
            Intent::Local => {
                // A dica marca uma jogada; em seguida ela é feita.
                let view = phones[*seat].game.view(*seat);
                let made = offers(id, &view)
                    .into_iter()
                    .find(|a| a == "lay" || a == "discard" || a.starts_with("add:"));
                match made.map(|a| phones[*seat].run(|g| g.intent(*seat, &a))) {
                    Some(Intent::Act(action)) => action,
                    _ => continue,
                }
            }
            Intent::Refused => continue,
        };
        let results: Vec<bool> = phones
            .iter_mut()
            .map(|p| p.run(|g| g.act(*seat, &action)))
            .collect();
        assert!(results.windows(2).all(|w| w[0] == w[1]), "{id}: {action}");
    }
    panic!("{id} com {people} não terminou");
}

#[test]
fn every_game_stays_equal_on_every_phone_until_the_end() {
    for id in NETWORKED {
        for people in 2..=seats(id) {
            for seed in 1..=4 {
                play_out(id, seed * 7919, people, usize::MAX);
            }
        }
    }
}

#[test]
fn a_departure_at_any_moment_does_not_stop_or_split_the_match() {
    for id in NETWORKED {
        for people in 2..=seats(id) {
            for quits in [0, 1, 2, 5, 9, 17] {
                play_out(id, 31 + quits as u64, people, quits);
            }
        }
    }
}

#[test]
fn nobody_acts_for_another_seat_or_sees_hidden_cards() {
    for id in ["truco_paulista", "fodinha", "buraco", "cacheta", "pife"] {
        let mut phone = Phone::new(id, 5, 4);
        let turn = (0..4)
            .find(|&me| !offers(id, &phone.game.view(me)).is_empty())
            .unwrap();
        let action = offers(id, &phone.game.view(turn))[0].clone();
        for other in (0..6).filter(|&s| s != turn) {
            assert!(!phone.run(|g| g.act(other, &action)), "{id} cadeira {other}");
        }
        assert!(phone.run(|g| g.act(turn, &action)), "{id} {action}");
    }
    // A carta comprada só aparece para quem comprou.
    let mut phone = Phone::new("cacheta", 5, 4);
    assert!(phone.run(|g| g.act(0, "draw")));
    let mine = phone.game.view(0)["message"].as_str().unwrap().to_owned();
    let theirs = phone.game.view(1)["message"].as_str().unwrap().to_owned();
    assert!(mine.starts_with("Você comprou "), "{mine}");
    assert_eq!(theirs, "P0 comprou uma carta.");
}

#[test]
fn a_table_needs_a_known_game_and_a_valid_number_of_people() {
    assert!(deal("xadrez", None).is_none());
    assert!(deal("purrinha", Some(vec!["A".into(); 4])).is_none());
    assert!(deal("onde_esta_as", Some(vec!["A".into(); 2])).is_none());
    assert!(deal("stop", Some(vec![])).is_none());
}

#[test]
fn the_shared_draw_is_fixed_forever() {
    // Aparelhos com versões diferentes da biblioteca têm de sortear igual.
    SHARED.set(Some(42));
    let first: Vec<usize> = (0..8).map(|_| random(52)).collect();
    SHARED.set(None);
    // Conferido com uma implementação independente do SplitMix64.
    assert_eq!(first, [9, 27, 10, 16, 46, 46, 49, 12]);
}
