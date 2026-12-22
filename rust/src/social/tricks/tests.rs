use super::*;

#[test]
fn deck_and_manilhas() {
    let mut cards: Vec<_> = deck().into_iter().map(Card::face).collect();
    cards.sort();
    cards.dedup();
    assert_eq!(cards.len(), 40);
    assert_eq!(Card(3, '♥').trump(), 4);
    assert_eq!(Card(7, '♥').trump(), 12);
    assert_eq!(Card(12, '♥').trump(), 11);
    let vira = Some(Card(13, '♣'));
    assert_eq!(Card(3, '♣').strength(vira), 9);
    assert_eq!(
        SUITS.map(|suit| Card(1, suit).strength(vira)),
        [10, 11, 12, 13]
    );
    let fixed = [Card(7, '♦'), Card(1, '♠'), Card(7, '♥'), Card(4, '♣')];
    assert_eq!(fixed.map(|c| c.strength(None)), [10, 11, 12, 13]);
    assert_eq!(Card(4, '♠').strength(None), 0);
}

#[test]
fn a_pair_shares_the_trick_but_two_solo_players_tie() {
    let mut table = Table::new(1, 3, true);
    table.plays = vec![Card(3, '♣'), Card(4, '♥'), Card(3, '♦'), Card(6, '♥')];
    assert_eq!(table.winner(true), Some(3));
    assert_eq!(table.winner(false), None);
    table.plays.swap(1, 2);
    assert_eq!(table.winner(true), None);
    table.next(None);
    assert_eq!(table.actor(), 3);
}

#[test]
fn complete_matches_using_only_actions_in_the_view() {
    for id in ["truco_paulista", "truco_mineiro", "fodinha", "sete_e_meio"] {
        for seed in 0..12 {
            let mut game = super::super::deal(id, None).unwrap();
            let initial = game.view(0);
            for invalid in [
                "",
                "next",
                "play/-1",
                "play/40",
                "play/+1",
                "guess/999",
                "fold",
            ] {
                assert!(!game.act(0, invalid));
                assert_eq!(game.view(0), initial);
            }
            for i in 0..1024 {
                let view = game.view(0);
                if view["over"] == true {
                    break;
                }
                let actions: Vec<_> = view["buttons"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .chain(view["hand"].as_array().unwrap())
                    .filter_map(|v| v["action"].as_str())
                    .collect();
                assert!(!actions.is_empty(), "{id}: {view}");
                let index = (seed + i) % actions.len();
                assert!(game.act(0, actions[index]), "{id}: {view}");
            }
            let end = game.view(0);
            assert_eq!(end["over"], true, "{id}: {end}");
            for action in [
                "play/0", "draw", "stand", "raise", "fold", "guess/0", "next",
            ] {
                assert!(!game.act(0, action));
            }
            assert_eq!(game.view(0), end);
        }
    }
}
