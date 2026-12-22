//! Offline search. Only standard FEN and UCI cross the Godot boundary.
mod eval;
mod nnue;
mod see;
mod syzygy;
use nnue::Acc;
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
    choose_warm(fen, previous, level, None)
}

// Only the transposition table is reusable. Never play a speculative move.
pub fn choose_warm(
    fen: &str,
    previous: &[String],
    level: usize,
    ponder: Option<Ponder>,
) -> Option<String> {
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get().min(2));
    choose_timed(fen, previous, level, ponder, None, threads)
}

pub fn choose_timed(
    fen: &str,
    previous: &[String],
    level: usize,
    mut ponder: Option<Ponder>,
    fixed_ms: Option<u64>,
    threads: usize,
) -> Option<String> {
    let board: Board = fen.parse().ok()?;
    LEVELS.get(level)?;
    let history = previous
        .iter()
        .filter_map(|key| format!("{key} 0 1").parse::<Board>().ok())
        .map(|b| position_id(&b))
        .collect();
    let mut search = Search::new(level, history);
    if level == 10
        && let Some(p) = ponder.as_mut()
    {
        p.finish(&board, &mut search);
    }
    let mut helper = None;
    if level == 10 {
        search.adaptive = fixed_ms.is_none();
        search.deadline = Instant::now() + Duration::from_millis(fixed_ms.unwrap_or(4800));
        if threads > 1 && opening(&board).is_none() && board.occupied().len() > 3 {
            let mut worker = Search::new(level, search.history.clone());
            worker.deadline = search.deadline;
            worker.adaptive = search.adaptive;
            worker.alternate = true;
            let copy = board.clone();
            helper = std::thread::Builder::new()
                .name("chess-search".into())
                .spawn(move || {
                    let m = worker.best(&copy)?;
                    Some((m, worker.completed, worker.score))
                })
                .ok();
        }
    }
    let mut best = search.best(&board)?;
    if let Some((m, depth, score)) = helper.and_then(|h| h.join().ok().flatten())
        && search.score < MATE - 100
        && (score >= MATE - 100
            || depth > search.completed
            || (depth == search.completed && score > search.score + 60))
    {
        best = m;
    }
    Some(util::display_uci_move(&board, best).to_string())
}

use std::sync::{
    Arc,
    atomic::{AtomicBool, Ordering},
};

pub struct Ponder {
    stop: Arc<AtomicBool>,
    job: Option<std::thread::JoinHandle<Option<(u64, u8, Vec<EntrySlot>)>>>,
}
type EntrySlot = Option<Entry>;
impl Drop for Ponder {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
    }
}
impl Ponder {
    pub fn start(fen: String, previous: Vec<String>) -> Option<Self> {
        let stop = Arc::new(AtomicBool::new(false));
        let cancel = stop.clone();
        let job = std::thread::Builder::new()
            .name("chess-ponder".into())
            .spawn(move || {
                let b: Board = fen.parse().ok()?;
                let mut history: Vec<_> = previous
                    .iter()
                    .filter_map(|s| format!("{s} 0 1").parse::<Board>().ok())
                    .map(|p| position_id(&p))
                    .collect();
                let mut guess = Search::new(5, history.clone());
                guess.cancel = Some(cancel.clone());
                let reply = guess.best(&b)?;
                if cancel.load(Ordering::Relaxed) {
                    return None;
                }
                let next = after(&b, reply);
                if opening(&next).is_some() {
                    return None;
                }
                history.push(position_id(&b));
                let mut warm = Search::new(10, history);
                warm.deadline = Instant::now() + Duration::from_millis(2400);
                warm.cancel = Some(cancel);
                warm.best(&next)?;
                Some((position_id(&next), next.halfmove_clock(), warm.table))
            })
            .ok()?;
        Some(Self {
            stop,
            job: Some(job),
        })
    }
    fn finish(&mut self, b: &Board, s: &mut Search) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(job) = self.job.take()
            && let Ok(Some((key, half, table))) = job.join()
            && key == position_id(b)
            && half == b.halfmove_clock()
        {
            s.table = table;
        }
    }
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
    alternate: bool,
    adaptive: bool,
    score: i32,
    quiet: [[[i16; 64]; 6]; 2],
    stack: [Acc; MAX_PLY + 1],
    null_at: Option<usize>,
    extensions: [u8; MAX_PLY + 1],
    cancel: Option<std::sync::Arc<std::sync::atomic::AtomicBool>>,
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
            alternate: false,
            adaptive: false,
            score: 0,
            quiet: [[[0; 64]; 6]; 2],
            stack: [Acc([[0; 16]; 2]); MAX_PLY + 1],
            null_at: None,
            extensions: [0; MAX_PLY + 1],
            cancel: None,
        }
    }

    fn repeated(&self, b: &Board, key: u64) -> bool {
        self.history
            .iter()
            .rev()
            .take((b.halfmove_clock() as usize).min(self.history.len() - self.null_at.unwrap_or(0)))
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
        if self.level == 10
            && let Some(m) = syzygy::pick(board, &self.history)
        {
            return Some(m);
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
        if self.alternate {
            roots.reverse();
        }
        let start = Instant::now();
        let hard = self.deadline;
        let mut stable = 0;
        let mut best = *roots.first()?;
        self.history.push(key);
        let mut previous = 0;
        self.stack[0] = Acc::new(board);
        'iteration: for depth in 2..=depth_limit {
            let mut window = if depth >= 5 && noise == 0 { 35 } else { INF };
            loop {
                let low = if window >= INF {
                    -INF
                } else {
                    previous - window
                };
                let high = if window >= INF {
                    INF
                } else {
                    previous + window
                };
                let mut alpha = low;
                let mut candidate = best;
                for &m in &roots {
                    let child = after(board, m);
                    self.stack[1] = self.stack[0].child(board, &child, m);
                    let beta = if noise == 0 { -alpha } else { INF };
                    // A sacrifice must survive an extra ply against all replies.
                    let sacrifice = self.level == 10
                        && depth >= 4
                        && (tactical(board, m)
                            || (m == best && board.piece_on(m.from) != Some(Piece::King)))
                        && see::gain(board, m) < -80;
                    let Some(score) =
                        self.search(&child, depth - 1 + i32::from(sacrifice), 1, -high, beta)
                    else {
                        break 'iteration;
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
                    if alpha >= high {
                        break;
                    }
                }
                if alpha <= low || alpha >= high {
                    window = (window * 4).min(INF);
                    continue;
                }
                stable = if candidate == best && (previous - alpha).abs() < 24 {
                    stable + 1
                } else {
                    0
                };
                self.score = alpha;
                if self.adaptive {
                    let critical = !board.checkers().is_empty()
                        || (previous - alpha).abs() > 75
                        || (tactical(board, candidate) && see::gain(board, candidate) < 0);
                    let ms = if critical {
                        4800
                    } else if stable >= 3 {
                        2300
                    } else {
                        3500
                    };
                    self.deadline = hard.min(start + Duration::from_millis(ms));
                }
                best = candidate;
                previous = alpha;
                self.completed = depth;
                if alpha >= MATE - MAX_PLY as i32 || roots.len() == 1 {
                    break 'iteration;
                }
                roots.sort_by_key(|&m| m != best);
                break;
            }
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
        if self.nodes & 255 == 0
            && ((self.completed > 0 && Instant::now() >= self.deadline)
                || self
                    .cancel
                    .as_ref()
                    .is_some_and(|v| v.load(std::sync::atomic::Ordering::Relaxed)))
        {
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
            return Some(evaluate(b, self.stack[ply]));
        }
        let initial_alpha = alpha;
        let mut best_score = -INF;
        if leaf && !check {
            best_score = evaluate(b, self.stack[ply]);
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

        // No null move in check, pawn endings, low material or a synthetic subtree.
        let side = b.side_to_move();
        let mut threat = false;
        if depth >= 4
            && !check
            && beta - alpha == 1
            && self.null_at.is_none()
            && beta.abs() < MATE - 100
            && b.halfmove_clock() < 90
            && (b.colors(side) & !(b.pieces(Piece::King) | b.pieces(Piece::Pawn))).len() >= 2
            && evaluate(b, self.stack[ply]) >= beta
            && let Some(pass) = b.null_move()
        {
            self.null_at = Some(self.history.len());
            self.stack[ply + 1] = self.stack[ply];
            self.extensions[ply + 1] = self.extensions[ply];
            let result = self.search(&pass, depth - 3 - depth / 6, ply + 1, -beta, 1 - beta);
            self.null_at = None;
            let score = -result?;
            if score >= beta {
                return Some(beta);
            }
            threat = score < -MATE + 100;
        }
        // Reverse futility is restricted to quiet non-PV nodes.
        if self.level == 10
            && (1..=3).contains(&depth)
            && !check
            && beta - alpha == 1
            && beta.abs() < MATE - 100
            && b.occupied().len() > 8
            && self.completed > 0
        {
            let static_score = evaluate(b, self.stack[ply]);
            if static_score >= beta + 120 * depth {
                return Some(static_score);
            }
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
                    let losing = m.promotion.is_none()
                        && VALUE[victim as usize] < VALUE[group.piece as usize]
                        && see::gain(b, m) < 0;
                    (if losing { -20000 } else { 10000 })
                        + 10 * (VALUE[victim as usize]
                            + m.promotion.map_or(0, |p| VALUE[p as usize]))
                        - VALUE[group.piece as usize]
                } else if killer == Some(m) {
                    9000
                } else {
                    self.quiet[side as usize][group.piece as usize][m.to as usize] as i32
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
            // Preserve forcing checks on the horizon and tactical recaptures.
            let forcing = self.level == 10 && depth == 1 && !child.checkers().is_empty() && noisy;
            let extend = depth > 0
                && self.completed > 0
                && self.extensions[ply] < 2
                && (check || threat || forcing);
            self.extensions[ply + 1] = self.extensions[ply] + u8::from(extend);
            self.stack[ply + 1] = self.stack[ply].child(b, &child, m);
            let d = depth - 1 + i32::from(extend);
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
                let probe = -self.search(
                    &child,
                    d - i32::from(reduce)
                        - i32::from(reduce && self.level == 10 && depth >= 6 && i >= 12 && !threat),
                    ply + 1,
                    -alpha - 1,
                    -alpha,
                )?;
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
                    if depth > 0 {
                        let h = &mut self.quiet[side as usize]
                            [b.piece_on(m.from).unwrap() as usize][m.to as usize];
                        let bonus = (depth * depth * 8).min(1024);
                        *h = (*h as i32 + bonus - bonus * (*h as i32) / 8000).min(8000) as i16;
                    }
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
    "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 e8g8 c2c3 d7d6 h2h3 c6a5 b3c2 c7c5 d2d4 d8c7 b1d2 c8d7",
    "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 d2d3 b7b5 a4b3 d7d6 c2c3 e8g8",
    "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5c6 d7c6 e1g1 f7f6 d2d4 e5d4 d1d4 d8d4 f3d4",
    "e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 d2d4 e4d6 b5c6 d7c6 d4e5 d6f5 d1d8 e8d8",
    "e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5 f1d3 f8e7 e1g1 e8g8",
    "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3 d7d6 e1g1 e8g8 f1e1 a7a6",
    "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1 g8f6 d2d3 d7d6 c2c3 e8g8",
    "e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4 e1g1 e8g8 d2d3 d7d6",
    "e2e4 e7e5 b1c3 g8f6 f1c4 f8c5 d2d3 d7d6",
    "e2e4 e7e5 f2f4 e5f4 g1f3 d7d5 e4d5 g8f6",
    "e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3 e7e5 d4b5 d7d6 c1g5 a7a6 b5a3 b7b5 g5f6 g7f6 c3d5",
    "e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 e7e6 b1c3 d8c7 c1e3 a7a6 d1d2 g8f6 e1c1",
    "e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g7g6 c2c4 f8g7 c1e3 g8f6 b1c3 e8g8",
    "e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 a7a6 f1d3 f8c5 d4b3 c5a7 d1e2",
    "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 c1e3 e7e5 d4b3 c8e6 f2f3",
    "e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 g8f6 g1f3 c7c6 f1c4 c8f5",
    "e2e4 e7e6 d2d4 d7d5 b1c3 f8b4 e4e5 c7c5 a2a3 b4c3 b2c3 g8e7",
    "e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5 e4g3 f5g6 h2h4 h7h6",
    "d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8 f1e2 e7e5 e1g1",
    "d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8 f1d3 d7d5 g1f3 c7c5 e1g1",
    "d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4 a2a4 c8f5 e2e3 e7e6",
    "d2d4 d7d5 c1f4 g8f6 e2e3 c7c5 c2c3 b8c6 b1d2 c8f5",
    "d2d4 d7d5 c2c4 e7e6 g1f3 g8f6 b1c3 f8e7 c1g5 e8g8 e2e3 h7h6",
    "g1f3 d7d5 g2g3 g8f6 f1g2 e7e6 e1g1 f8e7 d2d4 e8g8",
    "c2c4 e7e5 b1c3 g8f6 g2g3 d7d5 c4d5 f6d5 f1g2 d5b6 g1f3",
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
    if board.fullmove_number() > 16 {
        return None;
    }
    for line in OPENINGS
        .iter()
        .copied()
        .chain(include_str!("continuations.txt").lines())
    {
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
