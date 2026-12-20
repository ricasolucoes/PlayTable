//! Static evaluation in centipawns from the side to move.
use cozy_chess::{
    BitBoard, Board, Color, Piece::*, Square, get_bishop_moves, get_king_moves, get_knight_moves,
    get_pawn_attacks, get_rook_moves,
};

pub const VALUE: [i32; 6] = [100, 320, 335, 510, 940, 0];

pub fn insufficient(b: &Board) -> bool {
    if !(b.pieces(Pawn) | b.pieces(Rook) | b.pieces(Queen)).is_empty() {
        return false;
    }
    let bishops = b.pieces(Bishop);
    let knights = b.pieces(Knight);
    (bishops | knights).len() <= 1
        || (knights.is_empty()
            && (bishops.is_subset(BitBoard::DARK_SQUARES)
                || bishops.is_subset(BitBoard::LIGHT_SQUARES)))
}

fn center(sq: Square) -> i32 {
    14 - (2 * sq.file() as i32 - 7).abs() - (2 * sq.rank() as i32 - 7).abs()
}

fn score(b: &Board, us: Color, phase: i32) -> i32 {
    let own = b.colors(us);
    let pawns = b.colored_pieces(us, Pawn);
    let enemy_pawns = b.colored_pieces(!us, Pawn);
    let occupied = b.occupied();
    let ring = get_king_moves(b.king(!us));
    let mut value = if b.colored_pieces(us, Bishop).len() >= 2 {
        32
    } else {
        0
    };
    let mut pressure = 0;
    for sq in own {
        let piece = b.piece_on(sq).unwrap();
        let rank = sq.rank().relative_to(us) as i32;
        let file = sq.file().bitboard();
        value += VALUE[piece as usize];
        let (attacks, weight) = match piece {
            Pawn => {
                let adjacent = sq.file().adjacent();
                if pawns.is_disjoint(adjacent) {
                    value -= 13;
                }
                if (pawns & file).len() > 1 {
                    value -= 10;
                }
                if !(get_pawn_attacks(sq, !us) & pawns).is_empty() {
                    value += 10;
                }
                let ahead = match us {
                    Color::White => BitBoard(u64::MAX << (8 * (rank + 1))),
                    Color::Black => BitBoard(u64::MAX >> (8 * (rank + 1))),
                };
                if enemy_pawns.is_disjoint(ahead & (file | adjacent)) {
                    value += [0, 6, 10, 18, 32, 58, 110, 0][rank as usize] * (48 - phase) / 24;
                }
                value += center(sq) * 2 + rank * 3;
                continue;
            }
            Knight => {
                value += 5 * center(sq) - 35;
                (get_knight_moves(sq), 4)
            }
            Bishop => {
                value += center(sq) - 10;
                (get_bishop_moves(sq, occupied), 4)
            }
            Rook => {
                if pawns.is_disjoint(file) {
                    value += if enemy_pawns.is_disjoint(file) {
                        22
                    } else {
                        11
                    };
                }
                if rank == 6 {
                    value += 16;
                }
                (get_rook_moves(sq, occupied), 2)
            }
            Queen => (
                get_rook_moves(sq, occupied) | get_bishop_moves(sq, occupied),
                1,
            ),
            King => {
                let shield = (get_king_moves(sq) & pawns).len() as i32;
                let safety = shield * 11 - rank * 12 - center(sq) * 3;
                value += (safety * phase + center(sq) * 6 * (24 - phase)) / 24;
                continue;
            }
        };
        value += (attacks & !own).len() as i32 * weight;
        pressure += (attacks & ring).len() as i32 * if piece == Queen { 2 } else { 1 };
    }
    value + (pressure * pressure * phase / 24).min(160)
}

pub fn evaluate(b: &Board) -> i32 {
    let phase = ((b.pieces(Knight) | b.pieces(Bishop)).len()
        + 2 * b.pieces(Rook).len()
        + 4 * b.pieces(Queen).len())
    .min(24) as i32;
    let us = b.side_to_move();
    score(b, us, phase) - score(b, !us, phase) + 8
}
