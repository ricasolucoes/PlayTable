use super::*;

fn position(line: &str) -> Board {
    let mut pos = Board::default();
    for uci in line.split_whitespace() {
        pos.play(util::parse_uci_move(&pos, uci).unwrap());
    }
    pos
}

fn mating_move(b: &Board) -> bool {
    b.generate_moves(|group| {
        group.into_iter().any(|m| {
            let child = after(b, m);
            !child.checkers().is_empty() && child.status() == GameStatus::Won
        })
    })
}

#[test]
fn book_is_legal_and_castles_in_uci() {
    for line in OPENINGS
        .iter()
        .copied()
        .chain(include_str!("continuations.txt").lines())
    {
        position(line);
    }
    let pos = position("e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6");
    assert_eq!(choose(&pos.to_string(), &[], 10).as_deref(), Some("e1g1"));
}

#[test]
fn all_levels_take_mate_and_defend_against_scholars_mate() {
    let win = position("f2f3 e7e5 g2g4");
    let danger = position("e2e4 e7e5 f1c4 b8c6 d1h5");
    for level in 0..=10 {
        let mut s = Search::new(level, vec![]);
        let m = s.best(&win).unwrap();
        assert_eq!(m.to_string(), "d8h4", "level {level}");
        let mut s = Search::new(level, vec![]);
        let defence = s.best(&danger).unwrap();
        assert!(
            !mating_move(&after(&danger, defence)),
            "level {level}: {defence}"
        );
    }
}

#[test]
fn top_level_forces_mate_in_two() {
    // White must give up the queen: Qxf8+ Rxf8 Rxf8#.
    let b: Board = "r4r1k/6pp/8/8/8/8/5Q2/5RK1 w - - 0 20".parse().unwrap();
    assert!(!mating_move(&b));
    let capture: Move = "f2f8".parse().unwrap();
    assert!(b.is_legal(capture));
    let reply = after(&b, capture);
    assert!(reply.generate_moves(|_| true));
    assert!(
        !reply.generate_moves(|group| group.into_iter().any(|m| !mating_move(&after(&reply, m))))
    );
    let mut s = Search::new(10, vec![]);
    let forced = after(&b, s.best(&b).unwrap());
    assert_eq!(forced.status(), GameStatus::Ongoing);
    assert!(
        !forced.generate_moves(|group| group.into_iter().any(|m| !mating_move(&after(&forced, m))))
    );
}

#[test]
fn draws_and_history() {
    let pos = position("e2e4");
    let same = position("e2e4 g8f6 g1f3 f6g8 f3g1");
    assert_eq!(position_id(&pos), position_id(&same));
    let key = position_id(&same);
    assert!(Search::new(10, vec![key, key]).best(&same).is_none());
    for fen in [
        "7k/8/5KQ1/8/8/8/8/8 b - - 0 1",
        "7k/7Q/6K1/8/8/8/8/8 b - - 0 1",
        "7k/8/5K2/8/8/8/8/8 w - - 0 1",
        "7k/8/5K2/8/8/8/8/R7 w - - 100 60",
    ] {
        assert!(choose(fen, &[], 10).is_none(), "{fen}");
    }
}

#[test]
fn timeout_keeps_a_legal_completed_iteration() {
    let b = position("e2e4 e7e5 d2d4");
    let mut s = Search::new(10, vec![]);
    s.deadline = Instant::now();
    assert!(b.is_legal(s.best(&b).unwrap()));
    assert_eq!(s.completed, 2);
}

#[test]
fn neural_updates_match_fresh_accumulators() {
    for line in OPENINGS.iter().copied().chain(["e2e4 a7a6 e4e5 d7d5 e5d6"]) {
        let mut b = Board::default();
        let mut acc = Acc::new(&b);
        for uci in line.split_whitespace() {
            let m = util::parse_uci_move(&b, uci).unwrap();
            let next = after(&b, m);
            acc = acc.child(&b, &next, m);
            assert_eq!(acc, Acc::new(&next), "{line} at {uci}");
            assert_eq!(
                acc.eval(cozy_chess::Color::White),
                -acc.eval(cozy_chess::Color::Black)
            );
            b = next;
        }
    }
    let b: Board = "1r5k/P7/8/8/8/8/8/7K w - - 0 1".parse().unwrap();
    for uci in ["a7b8q", "a7a8n"] {
        let m = util::parse_uci_move(&b, uci).unwrap();
        let next = after(&b, m);
        assert_eq!(Acc::new(&b).child(&b, &next, m), Acc::new(&next));
    }
}

#[test]
fn static_exchange_accounts_for_recaptures() {
    let b = position("e2e4 e7e5 d1h5 b8c6");
    assert_eq!(see::gain(&b, "h5e5".parse().unwrap()), 100 - 940);
    let b = position("e2e4 a7a6 e4e5 d7d5");
    assert_eq!(see::gain(&b, "e5d6".parse().unwrap()), 0);
}

#[test]
fn development_and_king_safety() {
    let b = position("e2e4 c7c5 g1f3 b8c6 b1c3 e7e5 a2a4 g8f6 b2b3 a7a6 h2h3 f8e7");
    let value = |uci: &str| {
        let next = after(&b, uci.parse().unwrap());
        -evaluate(&next, Acc::new(&next))
    };
    assert!(value("f1e2") > value("g2g4"));
    let b = position("e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3");
    assert_eq!(opening(&b), util::parse_uci_move(&b, "e8g8").ok());
}

#[test]
fn speculative_cache_requires_the_predicted_position() {
    let start = position_id(&Board::default());
    for hit in [false, true] {
        let mut s = Search::new(10, vec![]);
        let mut p = Ponder {
            stop: Arc::new(AtomicBool::new(false)),
            job: Some(std::thread::spawn(move || Some((start, 0, vec![None; 8])))),
        };
        let b = if hit {
            Board::default()
        } else {
            position("d2d4")
        };
        p.finish(&b, &mut s);
        assert_eq!(s.table.len() == 8, hit);
    }
}

#[test]
fn three_man_endings_and_symmetry() {
    for (fen, promote) in [
        ("8/P7/8/8/8/8/7k/5K2 w - - 0 1", "a7a8"),
        ("5k2/7K/8/8/8/8/7p/8 b - - 0 1", "h2h1"),
    ] {
        let b: Board = fen.parse().unwrap();
        let m = syzygy::pick(&b, &[]).unwrap();
        assert!(m.to_string().starts_with(promote));
        assert!(matches!(m.promotion, Some(Piece::Queen | Piece::Rook)));
    }
    let b: Board = "7k/8/5KQ1/8/8/8/8/8 w - - 99 54".parse().unwrap();
    assert_eq!(
        after(&b, syzygy::pick(&b, &[]).unwrap()).status(),
        GameStatus::Won
    );
    let b: Board = "8/8/8/8/8/2k5/3R4/7K b - - 0 1".parse().unwrap();
    assert_eq!(syzygy::pick(&b, &[]).unwrap().to_string(), "c3d2");
    assert_eq!(syzygy::pick(&Board::default(), &[]), None);
}

#[test]
fn fixed_parallel_search_is_legal() {
    let b = position("e2e4 d7d6 g1f3");
    let m = choose_timed(&b.to_string(), &[], 10, None, Some(50), 2).unwrap();
    assert!(b.is_legal(util::parse_uci_move(&b, &m).unwrap()));
}

#[test]
#[ignore = "timed release benchmark"]
fn compare_search_limits() {
    let b = position("e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3 f8c5");
    for level in [0, 3, 5, 7, 9, 10] {
        let start = Instant::now();
        let mut s = Search::new(level, vec![]);
        let m = s.best(&b).unwrap();
        println!(
            "level={level} best={m} depth={} nodes={} elapsed={:?}",
            s.completed,
            s.nodes,
            start.elapsed()
        );
        assert!(b.is_legal(m));
    }
}
