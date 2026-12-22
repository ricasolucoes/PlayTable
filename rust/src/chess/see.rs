//! Static exchange evaluation: follow the least valuable legal recapture,
//! resolving pins, discovered attackers, promotions and en passant on the board.
use super::{VALUE, after};
use cozy_chess::{
    Board, Move, Piece::*, Square, get_bishop_moves, get_king_moves, get_knight_moves,
    get_pawn_attacks, get_rook_moves,
};

pub fn gain(b: &Board, m: Move) -> i32 {
    let captured = b.piece_on(m.to).map_or_else(
        || i32::from(b.piece_on(m.from) == Some(Pawn) && m.from.file() != m.to.file()) * 100,
        |p| VALUE[p as usize],
    );
    let promotion = m.promotion.map_or(0, |p| VALUE[p as usize] - 100);
    captured + promotion - recapture(&after(b, m), m.to)
}

fn recapture(b: &Board, to: Square) -> i32 {
    let side = b.side_to_move();
    let victim = b.piece_on(to).unwrap();
    if victim == King {
        return 0;
    }
    for piece in [Pawn, Knight, Bishop, Rook, Queen, King] {
        let sources = b.colored_pieces(side, piece);
        if sources.is_empty() {
            continue;
        }
        let attacks = match piece {
            Pawn => get_pawn_attacks(to, !side),
            Knight => get_knight_moves(to),
            Bishop => get_bishop_moves(to, b.occupied()),
            Rook => get_rook_moves(to, b.occupied()),
            Queen => get_bishop_moves(to, b.occupied()) | get_rook_moves(to, b.occupied()),
            King => get_king_moves(to),
        };
        for from in sources & attacks {
            let promotion = (piece == Pawn
                && to.rank().relative_to(side) == cozy_chess::Rank::Eighth)
                .then_some(Queen);
            let m = Move {
                from,
                to,
                promotion,
            };
            if b.is_legal(m) {
                return gain(b, m).max(0);
            }
        }
    }
    0
}
