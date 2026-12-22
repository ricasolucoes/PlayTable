//! Local DTZ table, normalized to White owning the extra man.
use super::*;
use cozy_chess::Color::*;

fn dtz(b: &Board) -> Option<i32> {
    static DATA: &[u8; 786432] = include_bytes!("dtz.bin");
    if b.occupied().len() != 3
        || b.castle_rights(White).short.is_some()
        || b.castle_rights(White).long.is_some()
        || b.castle_rights(Black).short.is_some()
        || b.castle_rights(Black).long.is_some()
    {
        return None;
    }
    let extra = (b.occupied() & !b.pieces(Piece::King)).next_square()?;
    let kind = match b.piece_on(extra)? {
        Piece::Pawn => 0,
        Piece::Rook => 1,
        Piece::Queen => 2,
        _ => return None,
    };
    let owner = b.color_on(extra)?;
    let flip = if owner == Black { 56 } else { 0 } ^ if extra as usize & 4 != 0 { 7 } else { 0 };
    let sq = extra as usize ^ flip;
    let side = usize::from(b.side_to_move() != owner);
    let key = ((kind * 2 + side) * 32 + sq / 8 * 4 + sq % 8) * 4096
        + (b.king(owner) as usize ^ flip) * 64
        + (b.king(!owner) as usize ^ flip);
    let d = DATA[key] as i8 as i32;
    Some(if d.abs() + i32::from(b.halfmove_clock()) > 100 {
        0
    } else {
        d
    })
}

pub(super) fn pick(b: &Board, history: &[u64]) -> Option<Move> {
    dtz(b)?;
    let mut best = None;
    let mut value = -INF;
    b.generate_moves(|moves| {
        for m in moves {
            let c = after(b, m);
            let score = if c.status() == GameStatus::Won {
                MATE
            } else if c.status() == GameStatus::Drawn
                || insufficient(&c)
                || history.iter().filter(|&&k| k == position_id(&c)).count() >= 2
            {
                0
            } else {
                let d = -dtz(&c).unwrap_or(0);
                d.signum() * (1000 - if c.halfmove_clock() == 0 { 0 } else { d.abs() })
            };
            if score > value {
                value = score;
                best = Some(m);
            }
        }
        false
    });
    best
}
