"""Expand three-man Syzygy WDL into signed bytes indexed by PT squares."""
import sys
from pathlib import Path

import chess
import chess.syzygy

data = bytearray(3 * 2 * 32 * 64 * 64)
with chess.syzygy.open_tablebase(sys.argv[1]) as tb:
    for i, piece in enumerate([chess.PAWN, chess.ROOK, chess.QUEEN]):
        b = chess.Board.empty()
        for sq in range(64):
            if sq % 8 >= 4 or (i == 0 and sq // 8 in (0, 7)):
                continue
            b.set_piece_at(sq, chess.Piece(piece, True))
            for white in range(64):
                if white == sq:
                    continue
                b.set_piece_at(white, chess.Piece(chess.KING, True))
                for black in range(64):
                    if black in (white, sq) or chess.square_distance(white, black) <= 1:
                        continue
                    b.set_piece_at(black, chess.Piece(chess.KING, False))
                    for side in (0, 1):
                        b.turn = not side
                        if b.was_into_check():
                            continue
                        score = tb.probe_wdl(b)
                        assert -128 < score < 128
                        key = ((2*i + side)*32 + (sq//8)*4 + sq%8)*4096 + white*64 + black
                        data[key] = score & 255
                    b.remove_piece_at(black)
                b.remove_piece_at(white)
            b.remove_piece_at(sq)
with Path(sys.argv[2]).open("xb") as out:
    out.write(data)
