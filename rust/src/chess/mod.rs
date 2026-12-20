//! Offline search. Only standard FEN and UCI cross the Godot boundary.
mod eval;
#[cfg(test)]
mod tests;

use cozy_chess::{Board, GameStatus, Move, Piece, Rank, Square, get_pawn_attacks, util};
use eval::{VALUE, evaluate, insufficient};
use std::time::{Duration, Instant};

const MATE: i32 = 30000;
const INF: i32 = 32000;
const MAX_PLY: usize = 64;

// Depth ceiling, milliseconds, and evaluation variation in centipawns.
// Every level first checks ALL moves and replies to catch immediate mates.
const LEVELS: [(i32, u64, i32); 11] = [
    (2, 50, 165),
    (2, 80, 85),
    (2, 120, 42),
    (3, 160, 25),
    (4, 220, 10),
    (5, 320, 0),
    (6, 480, 0),
    (8, 750, 0),
    (10, 1200, 0),
    (14, 2000, 0),
    (24, 3500, 0),
];

pub fn choose(fen: &str, previous: &[String], level: usize) -> Option<String> {
    let board: Board = fen.parse().ok()?;
    let history = previous
        .iter()
        .filter_map(|key| format!("{key} 0 1").parse::<Board>().ok())
        .map(|b| position_id(&b))
        .collect();
    let mut search = Search::new(level, history);
    let best = search.best(&board)?;
    Some(util::display_uci_move(&board, best).to_string())
}

// Ignore an en passant file unless a legal capture distinguishes this position.
fn position_id(b: &Board) -> u64 {
    if let Some(file) = b.en_passant() {
        let side = b.side_to_move();
        let to = Square::new(file, Rank::Sixth.relative_to(side));
        let possible = get_pawn_attacks(to, !side) & b.colored_pieces(side, Piece::Pawn);
        if possible.iter().any(|from| {
            b.is_legal(Move {
                from,
                to,
                promotion: None,
            })
        }) {
            return b.hash();
        }
    }
    b.hash_without_ep()
}

#[derive(Clone, Copy)]
enum Bound {
    Upper,
    Lower,
    Exact,
}

#[derive(Clone, Copy)]
struct Entry {
    key: u64,
    depth: i32,
    score: i32,
    bound: Bound,
    best: Move,
}

struct Search {
    level: usize,
    deadline: Instant,
    table: Vec<Option<Entry>>,
    killers: [Option<Move>; MAX_PLY],
    history: Vec<u64>,
    nodes: u64,
    completed: i32,
}

fn after(b: &Board, m: Move) -> Board {
    let mut child = b.clone();
    child.play_unchecked(m);
    child
}

fn tactical(b: &Board, m: Move) -> bool {
    m.promotion.is_some()
        || b.colors(!b.side_to_move()).has(m.to)
        || (m.from.file() != m.to.file() && b.pieces(Piece::Pawn).has(m.from))
}

impl Search {
    fn new(level: usize, history: Vec<u64>) -> Self {
        Self {
            level,
            deadline: Instant::now() + Duration::from_millis(LEVELS[level].1),
            table: vec![None; 1 << if level < 5 { 12 } else { 18 }],
            killers: [None; MAX_PLY],
            history,
            nodes: 0,
            completed: 0,
        }
    }

    fn repeated(&self, b: &Board, key: u64) -> bool {
        self.history
            .iter()
            .rev()
            .take(b.halfmove_clock() as usize)
            .filter(|&&id| id == key)
            .nth(1)
            .is_some()
    }

    fn best(&mut self, board: &Board) -> Option<Move> {
        let key = position_id(board);
        if board.status() != GameStatus::Ongoing || insufficient(board) || self.repeated(board, key)
        {
            return None;
        }
        if self.level >= 5
            && let Some(m) = opening(board)
        {
            return Some(m);
        }
        let (depth_limit, _, noise) = LEVELS[self.level];
        let mut seed = [0u8; 4];
        if noise > 0 {
            let _ = getrandom::fill(&mut seed);
        }
        let mut random = u32::from_ne_bytes(seed);
        let mut roots = Vec::new();
        board.generate_moves(|group| {
            roots.extend(group);
            false
        });
        let mut best = *roots.first()?;
        self.history.push(key);
        // A completed iteration is the only source of a move, even on a slow phone.
        for depth in 2..=depth_limit {
            let mut alpha = -INF;
            let mut candidate = best;
            let mut interrupted = false;
            for &m in &roots {
                let child = after(board, m);
                let beta = if noise == 0 { -alpha } else { INF };
                let Some(score) = self.search(&child, depth - 1, 1, -INF, beta) else {
                    interrupted = true;
                    break;
                };
                let mut score = -score;
                if noise > 0 && score.abs() < MATE - MAX_PLY as i32 {
                    random = random.wrapping_mul(1664525).wrapping_add(1013904223);
                    score += (random >> 16) as i32 % (2 * noise + 1) - noise;
                }
                if score > alpha {
                    alpha = score;
                    candidate = m;
                }
            }
            if interrupted {
                break;
            }
            best = candidate;
            self.completed = depth;
            if alpha >= MATE - MAX_PLY as i32 || roots.len() == 1 {
                break;
            }
            roots.sort_by_key(|&m| m != best);
        }
        self.history.pop();
        Some(best)
    }

    // Negamax with principal variation search. None unwinds a timeout without
    // saving incomplete scores. Negative depth is capture search.
    fn search(
        &mut self,
        b: &Board,
        depth: i32,
        ply: usize,
        mut alpha: i32,
        beta: i32,
    ) -> Option<i32> {
        self.nodes += 1;
        if self.completed > 0 && self.nodes & 255 == 0 && Instant::now() >= self.deadline {
            return None;
        }
        let check = !b.checkers().is_empty();
        if !b.generate_moves(|_| true) {
            return Some(if check { -MATE + ply as i32 } else { 0 });
        }
        let id = position_id(b);
        if b.halfmove_clock() >= 100 || insufficient(b) || self.repeated(b, id) {
            return Some(0);
        }

        let leaf = depth <= 0;
        // Keep the first pass bounded. Subsequent passes extend through
        // exchanges and search every evasion while in check.
        if ply >= MAX_PLY || depth <= -9 || (leaf && self.completed == 0) {
            return Some(evaluate(b));
        }
        let initial_alpha = alpha;
        let mut best_score = -INF;
        if leaf && !check {
            best_score = evaluate(b);
            if best_score >= beta {
                return Some(best_score);
            }
            alpha = alpha.max(best_score);
        }

        // Close to the 50-move limit a position with a different clock is
        // not interchangeable. Mate distances are root-relative, never cached.
        let key = id ^ (b.halfmove_clock().saturating_sub(65) as u64).rotate_left(32);
        let slot = (key as usize) & (self.table.len() - 1);
        let entry = self.table[slot].filter(|e| e.key == key);
        if !leaf
            && let Some(e) = entry
            && e.depth >= depth
            && match e.bound {
                Bound::Exact => true,
                Bound::Upper => e.score <= alpha,
                Bound::Lower => e.score >= beta,
            }
        {
            return Some(e.score);
        }

        let killer = self.killers[ply];
        let mut moves = Vec::with_capacity(if leaf { 8 } else { 40 });
        b.generate_moves(|group| {
            for m in group {
                let noisy = tactical(b, m);
                if leaf && !check && !noisy {
                    continue;
                }
                let order = if entry.is_some_and(|e| e.best == m) {
                    100_000
                } else if noisy {
                    let victim = b.piece_on(m.to).unwrap_or(Piece::Pawn);
                    10000
                        + 10 * (VALUE[victim as usize]
                            + m.promotion.map_or(0, |p| VALUE[p as usize]))
                        - VALUE[group.piece as usize]
                } else if killer == Some(m) {
                    5000
                } else {
                    0
                };
                moves.push((-order, m, noisy));
            }
            false
        });
        moves.sort_unstable_by_key(|t| t.0);
        let mut best = None;
        self.history.push(id);
        for (i, &(_, m, noisy)) in moves.iter().enumerate() {
            let child = after(b, m);
            let d = depth - 1;
            let score = if i == 0 || leaf {
                -self.search(&child, d, ply + 1, -beta, -alpha)?
            } else {
                // Verify late quiet moves at full depth if they improve alpha.
                let reduce = depth >= 4
                    && i >= 5
                    && !noisy
                    && !check
                    && child.checkers().is_empty()
                    && killer != Some(m);
                let probe =
                    -self.search(&child, d - i32::from(reduce), ply + 1, -alpha - 1, -alpha)?;
                if probe > alpha && (reduce || probe < beta) {
                    -self.search(&child, d, ply + 1, -beta, -alpha)?
                } else {
                    probe
                }
            };
            if score > best_score {
                best_score = score;
                best = Some(m);
            }
            alpha = alpha.max(score);
            if alpha >= beta {
                if !noisy {
                    self.killers[ply] = Some(m);
                }
                break;
            }
        }
        self.history.pop();
        if !leaf
            && self.completed > 0
            && best_score.abs() < MATE - MAX_PLY as i32
            && let Some(best) = best
        {
            let bound = if best_score <= initial_alpha {
                Bound::Upper
            } else if best_score >= beta {
                Bound::Lower
            } else {
                Bound::Exact
            };
            self.table[slot] = Some(Entry {
                key,
                depth,
                score: best_score,
                bound,
                best,
            });
        }
        Some(best_score)
    }
}

// Short classical lines for both colours. Compare positions including side,
// castling and legal en passant rights, so a deviation resumes normal search.
const OPENINGS: &[&str] = &[
    "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7",
    "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d4 e5d4",
    "e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6",
    "e2e4 e7e5 d1h5 b8c6 f1c4 g7g6 h5f3 g8f6",
    "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3",
    "e2e4 e7e6 d2d4 d7d5 b1c3",
    "e2e4 c7c6 d2d4 d7d5 b1c3",
    "d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7",
    "d2d4 d7d5 g1f3 g8f6 c1f4 e7e6",
    "c2c4 e7e5 b1c3 g8f6",
    "g1f3 d7d5 d2d4 g8f6",
];

fn opening(board: &Board) -> Option<Move> {
    if board.fullmove_number() > 5 {
        return None;
    }
    for line in OPENINGS {
        let mut pos = Board::default();
        for uci in line.split_whitespace() {
            let m = util::parse_uci_move(&pos, uci).ok()?;
            if pos.same_position(board) && board.is_legal(m) {
                return Some(m);
            }
            pos.play(m);
        }
    }
    None
}
