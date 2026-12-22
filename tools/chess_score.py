"""Summarize paired PGN matches for the same two engines."""
import math
import sys
from collections import defaultdict

import chess.pgn

pairs = defaultdict(list)
for path in sys.argv[1:]:
    with open(path) as stream:
        while (game := chess.pgn.read_game(stream)) is not None:
            if game.errors:
                raise ValueError(game.errors)
            h = game.headers
            white = h["White"]
            black = h["Black"]
            if white == black or h["Result"] == "*":
                raise ValueError(h)
            key = (h["Event"], h.get("Opening", "Start"), *sorted((white, black)))
            pairs[key].append((white, {"1-0": 1, "0-1": 0, "1/2-1/2": .5}[h["Result"]]))

groups = defaultdict(list)
for (event, opening, a, b), games in pairs.items():
    if sum(w == a for w, _ in games)*2 != len(games):
        raise ValueError(f"Missing reversed colors for {opening} in {event}")
    groups[event, a, b].extend(v if w == a else 1-v for w, v in games)

for (event, a, b), scores in groups.items():
    p = sum(scores)/len(scores)
    # Raw point estimate only. A sweep has no finite maximum-likelihood estimate.
    delta = round(400*math.log10(p/(1-p))) if 0 < p < 1 else "indefinido"
    print(event, a, "x", b, "V/E/D", *(scores.count(i) for i in (1, .5, 0)),
          "diferença Elo descritiva", delta, "partidas", len(scores))
