//! Piece-square network. Two perspectives share the same Q8 weights.
use cozy_chess::{Board, Color, Move, Square};

const NET: &[u8; 769 * 32] = include_bytes!("weights-v3.bin");
const fn weights() -> [[i16; 16]; 769] {
    let mut rows = [[0; 16]; 769];
    let mut i = 0;
    while i < 769 * 16 {
        rows[i / 16][i % 16] = i16::from_le_bytes([NET[2 * i], NET[2 * i + 1]]);
        i += 1;
    }
    rows
}
static W: [[i16; 16]; 769] = weights();

#[derive(Clone, Copy, PartialEq, Debug)]
pub(super) struct Acc(pub [[i16; 16]; 2]);
impl Acc {
    pub fn new(b: &Board) -> Self {
        let mut a = Self([[128; 16]; 2]);
        for sq in b.occupied() {
            a.change(b, sq, 1);
        }
        a
    }
    #[inline]
    fn change(&mut self, b: &Board, sq: Square, sign: i16) {
        let p = b.piece_on(sq).unwrap() as usize * 64;
        let side = b.color_on(sq).unwrap() as usize;
        let white = &W[p + side * 384 + sq as usize];
        let black = &W[p + (1 - side) * 384 + (sq as usize ^ 56)];
        for i in 0..16 {
            self.0[0][i] += sign * white[i];
            self.0[1][i] += sign * black[i];
        }
    }
    pub fn child(mut self, b: &Board, next: &Board, m: Move) -> Self {
        let changed = (b.occupied() ^ next.occupied()) | m.to.bitboard();
        for sq in changed & b.occupied() {
            self.change(b, sq, -1);
        }
        for sq in changed & next.occupied() {
            self.change(next, sq, 1);
        }
        self
    }
    pub fn eval(self, side: Color) -> i32 {
        let mut sum = 0;
        for i in 0..16 {
            let diff = self.0[0][i].clamp(0, 256) - self.0[1][i].clamp(0, 256);
            sum += diff as i32 * W[768][i] as i32;
        }
        (sum * 100 / 65536).clamp(-120, 120) * if side == Color::White { 1 } else { -1 }
    }
}
