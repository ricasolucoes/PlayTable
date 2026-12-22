//! One FEN followed by pipe-separated repetition keys per line. Prefix ! to ponder.
#[path = "../src/chess/mod.rs"]
mod chess;

fn main() {
    let mut args = std::env::args().skip(1);
    let ms = args.next().map(|s| s.parse::<u64>().expect("milliseconds"));
    let threads = args
        .next()
        .map_or(1, |s| s.parse::<usize>().expect("threads"));
    let mut pending = None;
    for line in std::io::stdin().lines().map_while(Result::ok) {
        let mut parts = line.split('|');
        let fen = parts.next().unwrap();
        let history = parts.map(String::from).collect::<Vec<_>>();
        if let Some(fen) = fen.strip_prefix('!') {
            pending = chess::Ponder::start(fen.to_string(), history);
            continue;
        }
        let m = if ms.is_some() {
            chess::choose_timed(fen, &history, 10, pending.take(), ms, threads)
        } else {
            chess::choose_warm(fen, &history, 10, pending.take())
        };
        println!("{}", m.as_deref().unwrap_or("0000"));
    }
}
