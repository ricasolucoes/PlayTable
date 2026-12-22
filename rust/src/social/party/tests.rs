use super::*;

fn act_guess(game: &mut Sticks) -> bool {
    let total = game.total();
    game.act(0, &format!("guess/{total}"))
}

#[test]
fn ace_tracks_the_actual_swaps_and_rejects_extra_picks() {
    let mut game = table("onde_esta_as", Crew::solo(1));
    for round in 1..=5 {
        let view = game.view(0);
        assert_eq!(view["round"], round);
        assert!(view["order"].is_null());
        assert!(!game.act(0, "next"));
        let swaps = view["swaps"].as_array().unwrap();
        assert_eq!(swaps.len(), round + 3);
        let mut order = view["start"].as_array().unwrap().clone();
        for pair in swaps {
            order.swap(
                pair[0].as_u64().unwrap() as usize,
                pair[1].as_u64().unwrap() as usize,
            );
        }
        let ace = order.iter().position(|card| card == 0).unwrap();
        assert!(!game.act(0, "choose/3"));
        assert!(game.act(0, &format!("choose/{ace}")));
        assert!(!game.act(0, "choose/0"));
        assert_eq!(game.view(0)["hits"], round);
        assert_eq!(game.view(0)["order"], json!(order));
        assert_eq!(game.act(0, "next"), round < 5);
    }
    assert_eq!(game.view(0)["finished"], true);
}

#[test]
fn sticks_only_shows_other_hands_after_the_last_guess() {
    let mut game = Sticks::new(Crew::solo(3));
    assert!(!game.act(0, "guess/1"));
    assert!(!game.act(0, "hide/4"));
    assert!(game.act(0, "hide/0"));
    assert!(!game.act(0, "hide/3"));
    assert!(game.view(0)["hidden"].is_null());
    assert!(game.view(0)["total"].is_null());
    assert!(!game.act(0, "guess/10"));
    assert!(act_guess(&mut game));
    assert_eq!(game.left, [2, 3, 3]);
    assert_eq!(game.view(0)["winner"], 0);
    assert!(game.act(0, "next"));
    assert!(!game.act(0, "hide/3"));
    assert!(game.act(0, "hide/1"));
    let rival = game.guesses[1].unwrap();
    assert!(game.guesses[2].is_some());
    assert!(!game.act(0, &format!("guess/{}", rival)));
    let free = (0..9).find(|n| !game.guesses.contains(&Some(*n))).unwrap();
    assert!(game.act(0, &format!("guess/{free}")));
    assert!(game.revealed());
}

#[test]
fn sticks_ends_when_one_hand_empties() {
    let mut game = Sticks {
        left: vec![1; 3],
        ..Sticks::new(Crew::solo(3))
    };
    assert!(game.act(0, "hide/0"));
    assert!(act_guess(&mut game));
    assert_eq!(game.view(0)["finished"], true);
    assert!(!game.act(0, "next"));
}

#[test]
fn dice_cancels_ties_and_forbids_reuse() {
    let mut game = Duel::new(Crew::solo(3));
    game.picks = vec![None, Some(6), Some(6)];
    game.dice = [4, 5];
    assert!(game.view(0)["picks"].is_null());
    assert!(!game.act(0, "choose/7"));
    assert!(game.act(0, "choose/1"));
    assert_eq!(game.score, [9, 0, 0]);
    assert!(!game.act(0, "choose/2"));
    for turn in 2..=6 {
        assert!(game.act(0, "next"));
        assert!(!game.act(0, "choose/1"));
        assert!(game.act(0, &format!("choose/{}", turn)));
        assert_eq!(game.view(0)["round"], turn);
        assert_eq!(game.available[0].len(), 6 - turn);
    }
    assert_eq!(game.view(0)["finished"], true);
    assert!(!game.act(0, "next"));
}

#[test]
fn stop_hides_entries_until_review_and_scores_every_round_once() {
    let mut game = stop(None);
    assert!(!game.act(0, "start/1"));
    assert!(!game.act(0, "start/7"));
    assert!(game.act(0, "start/2"));
    let mut drawn = Vec::new();
    for round in 1..=3 {
        for i in 0..2 {
            assert_eq!(game.view(0)["player"], i);
            assert!(game.view(0)["answers"].is_null());
            assert!(game.view(0)["letter"].is_null());
            assert!(game.act(0, "ready"));
            assert!(!game.act(0, "send/[]"));
            let letter = game.view(0)["letter"].as_str().unwrap().to_owned();
            if i == 0 {
                assert!(!drawn.contains(&letter));
                drawn.push(letter.clone());
            }
            let word = if i == 0 {
                format!("{letter}Á")
            } else {
                format!("{letter}a ")
            };
            assert!(game.act(0, &format!(
                "send/{}",
                json!([word, "X", "", format!("{letter}{i}")])
            )));
        }
        assert_eq!(game.view(0)["answers"][0]["points"], 5);
        assert!(game.act(0, "toggle/1"));
        assert_eq!(game.view(0)["answers"][0]["points"], 10);
        assert_eq!(game.view(0)["answers"][1]["points"], 0);
        assert!(game.act(0, "confirm"));
        assert!(!game.act(0, "toggle/1"));
        assert_eq!(game.view(0)["answers"][0]["points"], 0);
        for _ in 1..4 {
            assert!(game.act(0, "confirm"));
        }
        assert!(!game.act(0, "confirm"));
        assert_eq!(game.view(0)["scores"], json!([15 * round, 5 * round]));
        assert_eq!(game.act(0, "next"), round < 3);
    }
    assert_eq!(game.view(0)["finished"], true);
}
