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

fn distance(a: Square, b: Square) -> i32 {
    (a.file() as i32 - b.file() as i32)
        .abs()
        .max((a.rank() as i32 - b.rank() as i32).abs())
}

fn score(b: &Board, us: Color, phase: i32) -> (i32, BitBoard) {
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
    let mut defended = BitBoard::EMPTY;
    let mut threatened = BitBoard::EMPTY;
    let king = b.king(us);
    let home = cozy_chess::Rank::First.relative_to(us).bitboard();
    let minors = b.pieces(Knight) | b.pieces(Bishop);
    let undeveloped = (own & home & minors).len() as i32;
    let opening = (phase - 14).max(0);
    value -= undeveloped * 2 * opening;
    if phase <= 6
        && (b.colors(!us) & !(b.pieces(King) | b.pieces(Pawn))).is_empty()
        && !(own & (b.pieces(Queen) | b.pieces(Rook))).is_empty()
    {
        value += 70 - 7 * distance(king, b.king(!us)) - 5 * center(b.king(!us));
    }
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
                let f = sq.file() as i32;
                let wing = !(2..=5).contains(&f);
                if wing {
                    value -= opening * (rank - 1).max(0) * if f >= 6 { 2 } else { 1 };
                } else if (3..=4).contains(&f) && (2..=3).contains(&rank) {
                    value += opening * 2;
                }
                if phase <= 10 {
                    value += (10 - phase) * (distance(b.king(!us), sq) - distance(king, sq));
                }
                let attacks = get_pawn_attacks(sq, us);
                defended |= attacks;
                threatened |= attacks;
                value += center(sq) + rank * (24 - phase) / 6;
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
                let mut safety = shield * 14 - rank * 15 - center(sq) * 3;
                let f = sq.file() as i32;
                let rights = b.castle_rights(us);
                if (2..=5).contains(&f) {
                    safety -= 16;
                    if rights.short.is_none() && rights.long.is_none() {
                        safety -= 38;
                    }
                } else if rank == 0 {
                    safety += 24;
                }
                for col in (f - 1).max(0)..=(f + 1).min(7) {
                    let mask = cozy_chess::File::index(col as usize).bitboard();
                    if pawns.is_disjoint(mask) {
                        safety -= if enemy_pawns.is_disjoint(mask) {
                            28
                        } else {
                            14
                        };
                    }
                }
                value += (safety * phase + center(sq) * 6 * (24 - phase)) / 24;
                continue;
            }
        };
        defended |= attacks;
        if piece != King {
            threatened |= attacks;
        }
        value += (attacks & !own).len() as i32 * weight;
        pressure += (attacks & ring).len() as i32 * if piece == Queen { 2 } else { 1 };
    }
    // Reward attacks on valuable targets and penalize loose pieces.
    for p in [Knight, Bishop, Rook, Queen] {
        let targets = b.colored_pieces(!us, p);
        value += (targets & threatened).len() as i32 * (VALUE[p as usize] / 40);
        value -= (b.colored_pieces(us, p) & !defended).len() as i32 * 8;
    }
    (
        value + (pressure * pressure * phase / 18).min(180),
        defended,
    )
}

pub(super) fn evaluate(b: &Board, acc: super::nnue::Acc) -> i32 {
    let phase = ((b.pieces(Knight) | b.pieces(Bishop)).len()
        + 2 * b.pieces(Rook).len()
        + 4 * b.pieces(Queen).len())
    .min(24) as i32;
    let us = b.side_to_move();
    let (ours, a) = score(b, us, phase);
    let (theirs, d) = score(b, !us, phase);
    let mut value = ours - theirs + 8;
    for (side, attacked, protected) in [(us, d, a), (!us, a, d)] {
        let holes = get_king_moves(b.king(side)) & attacked & !protected;
        let danger = (holes.len() as i32).pow(2) * phase / 5;
        let pinned = (b.pinned() & attacked & b.colors(side)).len() as i32;
        let penalty = danger.min(95) + if side == us { pinned * 18 } else { 0 };
        value += if side == us { -penalty } else { penalty };
        for sq in b.colors(side) & attacked & !protected {
            value += VALUE[b.piece_on(sq).unwrap() as usize] / if side == us { -12 } else { 6 };
        }
    }
    value + acc.eval(us) * phase / 48
}
