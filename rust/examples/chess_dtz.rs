//! Derive distance to a zeroing move from three-man Syzygy outcomes.
use cozy_chess::{BoardBuilder, Color::*, Piece::*};
fn main() {
    let args: Vec<_> = std::env::args().collect();
    let outcomes = std::fs::read(&args[1]).unwrap();
    assert_eq!(outcomes.len(), 786432);
    let mut graph = vec![Vec::new(); outcomes.len()];
    let mut distance = vec![0i8; outcomes.len()];
    for (i, &outcome) in outcomes.iter().enumerate() {
        if outcome == 0 {
            continue;
        }
        let mut build = BoardBuilder::empty();
        let p = (i / 4096) % 32;
        build.board[p / 4 * 8 + p % 4] = Some(([Pawn, Rook, Queen][i / 262144], White));
        build.board[i / 64 % 64] = Some((King, White));
        build.board[i % 64] = Some((King, Black));
        build.side_to_move = if i / 131072 % 2 == 0 { White } else { Black };
        let b = build.build().unwrap();
        let mut legal = 0;
        b.generate_moves(|group| {
            for m in group {
                legal += 1;
                let mut c = b.clone();
                c.play_unchecked(m);
                let Some(extra) = (c.occupied() & !c.pieces(King)).next_square() else {
                    continue;
                };
                let kind = match c.piece_on(extra).unwrap() {
                    Pawn => 0,
                    Rook => 1,
                    Queen => 2,
                    _ => continue,
                };
                let flip = if extra as usize & 4 != 0 { 7 } else { 0 };
                let sq = extra as usize ^ flip;
                let j = ((kind * 2 + usize::from(c.side_to_move() == Black)) * 32
                    + sq / 8 * 4
                    + sq % 8)
                    * 4096
                    + (c.king(White) as usize ^ flip) * 64
                    + (c.king(Black) as usize ^ flip);
                if outcomes[j] as i8 == -(outcome as i8) {
                    if c.halfmove_clock() == 0 || c.status() == cozy_chess::GameStatus::Won {
                        distance[i] = 1;
                    } else {
                        graph[i].push(j);
                    }
                }
            }
            false
        });
        if legal == 0 {
            distance[i] = -1;
        } else if outcome as i8 == -2 {
            assert_eq!(legal, graph[i].len());
        }
    }
    // Resolve wins in ascending distance, losses once every reply is resolved.
    for d in 1..100 {
        for (i, edges) in graph.iter().enumerate() {
            if distance[i] != 0 || outcomes[i] == 0 {
                continue;
            }
            if outcomes[i] == 2 && edges.iter().any(|&j| distance[j] == -d) {
                distance[i] = d + 1;
            } else if outcomes[i] as i8 == -2
                && edges.iter().all(|&j| distance[j] > 0 && distance[j] <= d)
            {
                distance[i] = -d - 1;
            }
        }
        if distance
            .iter()
            .zip(&outcomes)
            .all(|(&x, &y)| x.signum() == (y as i8).signum())
        {
            break;
        }
    }
    assert!(
        distance
            .iter()
            .zip(&outcomes)
            .all(|(&x, &y)| x.signum() == (y as i8).signum())
    );
    let mut output = std::fs::File::create_new(&args[2]).unwrap();
    std::io::Write::write_all(
        &mut output,
        &distance.iter().map(|&x| x as u8).collect::<Vec<_>>(),
    )
    .unwrap();
}
