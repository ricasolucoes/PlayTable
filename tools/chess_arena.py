"""Paired PlayTable matches. Python chess 2.0. Outputs a fresh PGN per run."""
import argparse
import shlex
import subprocess
import time
from contextlib import ExitStack
from pathlib import Path

import chess
import chess.engine
import chess.pgn


def play(args, stream, line, white, game_id):
    with ExitStack() as stack:
        def launch(command):
            proc = subprocess.Popen(shlex.split(command), text=True, stdin=-1, stdout=-1)
            stack.callback(proc.wait)
            stack.callback(proc.stdin.close)
            return proc

        engines = {white: launch(args.engine)}
        if args.peer:
            engines[not white] = launch(args.peer)
            opponent = args.peer_name
        else:
            sf = chess.engine.SimpleEngine.popen_uci(args.stockfish)
            stack.callback(sf.quit)
            sf.configure({"Threads": 1, "Hash": 64, "Skill Level": 20})
            opponent = sf.id["name"]

        b = chess.Board()
        g = chess.pgn.Game()
        g.headers.update(Event=args.name + " vs " + opponent, Round=str(game_id),
                         White=args.name if white else opponent,
                         Black=opponent if white else args.name,
                         TimeControl="?", Opening=line or "Start")
        history = []
        node = g

        def push(m):
            nonlocal node
            history.append(" ".join(b.fen().split()[:4]))
            b.push(m)
            node = node.add_variation(m)

        for san in line.split():
            push(b.parse_san(san))
        while not (b.is_game_over() or b.is_repetition(3) or b.is_fifty_moves()):
            start = time.monotonic()
            pt = engines.get(b.turn)
            if pt:
                print("|".join([b.fen()] + history), file=pt.stdin, flush=True)
                m = b.parse_uci(pt.stdout.readline().strip())
                if not m or m not in b.legal_moves:
                    raise ValueError(m)
            else:
                result = sf.play(b, chess.engine.Limit(time=args.seconds), info=chess.engine.INFO_ALL)
                m = result.move
                node.set_eval(result.info["score"], result.info["depth"])
            elapsed = time.monotonic() - start
            print(game_id, b.ply()+1, "PT" if b.turn == white else opponent,
                  b.san(m), round(elapsed, 3), flush=True)
            push(m)
            node.set_emt(elapsed)
            if pt and args.ponder and not b.is_game_over():
                print("!" + "|".join([b.fen()] + history), file=pt.stdin, flush=True)
        g.headers["Result"] = b.result() if b.is_game_over() else "1/2-1/2"
        print(g, file=stream, end="\n\n", flush=True)
        print(g.headers["Result"], b.fen(), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine")
    parser.add_argument("output", type=Path)
    other = parser.add_mutually_exclusive_group(required=True)
    other.add_argument("--stockfish")
    other.add_argument("--peer")
    parser.add_argument("--name", default="PlayTable V3")
    parser.add_argument("--peer-name", default="PlayTable V2")
    parser.add_argument("--seconds", type=float, default=3.5)
    parser.add_argument("--ponder", action="store_true")
    parser.add_argument("--opening", action="append")
    parser.add_argument("--color", choices=["white", "black", "both"], default="both")
    args = parser.parse_args()
    with args.output.open("x") as stream:
        for i, opening in enumerate(args.opening or [""]):
            for white in [True, False]:
                if args.color in ("both", "white" if white else "black"):
                    play(args, stream, opening, white, i*2 + 2 - int(white))
