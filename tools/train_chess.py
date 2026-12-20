"""Offline training. Python 3.13, chess 2.0, numpy, Stockfish 19 as static labeler."""
import random
import subprocess
import sys
from pathlib import Path

import chess
import numpy as np

random.seed(91)
rng = np.random.default_rng(91)
# Play random legal games with an exchange bias. Exclude checks, hanging
# material and extreme imbalances to learn a positional residual.
rows = []
seen = set()
def positions():
    # Include complete self-play games from the paired arena before sampling.
    import chess.pgn
    for game in range(65000):
        if len(rows) >= 230000:
            break
        yield from random_positions(game)
    print("random positions",len(rows),flush=True)
    for path in sys.argv[3:]:
        with open(path) as stream:
            while (g := chess.pgn.read_game(stream)) is not None:
                if g.errors:
                    raise ValueError(g.errors)
                b = g.board()
                for m in g.mainline_moves():
                    b.push(m)
                    if not b.is_check():
                        yield b


def random_positions(game):
    b = chess.Board()
    for ply in range(70):
        moves = list(b.legal_moves)
        if not moves:
            break
        captures = [m for m in moves if b.is_capture(m)]
        b.push(random.choice(captures if captures and random.random() < .32 else moves))
        if b.is_check() or ply < 2 or ply % 2 != game % 2:
            continue
        yield b

for b in positions():
        material = 0
        features = []
        for sq, p in b.piece_map().items():
            value = [0,100,320,335,510,940,0][p.piece_type]
            if value and b.is_attacked_by(not p.color, sq) and not b.is_attacked_by(p.color, sq):
                break
            material += value if p.color else -value
            features.append(sq + (p.piece_type-1)*64 + (0 if p.color else 384))
        else:
            key = tuple(features)
            if abs(material) < 400 and key not in seen:
                rows.append((b.fen(), material, features))
                seen.add(key)
random.shuffle(rows)
print('positions',len(rows),flush=True)
labels = []
for i in range(0,len(rows),3000):
    batch = rows[i:i+3000]
    cmds = ''.join('position fen '+fen+'\neval\n' for fen,_,_ in batch)
    out = subprocess.check_output([sys.argv[1]], input=cmds+'quit\n', text=True)
    scores = [float(l.split()[2]) for l in out.splitlines()
              if l.startswith('NNUE evaluation') and 'white side' in l]
    assert len(scores)==len(batch)
    labels.extend(scores)
x = np.zeros((len(rows),768),dtype=np.uint8)
for i,(_,mat,features) in enumerate(rows):
    x[i,features] = 1
    labels[i] -= mat/100
y = np.clip(np.array(labels,dtype='f'),-2,2)
flip = (np.arange(768)^56)+384
x = np.stack([x,x[:,flip%768]],1)
# Shared piece-square embeddings and two mirrored clipped-ReLU accumulators.
w = rng.normal(0,.045,(768,16)).astype('f')
v = rng.normal(0,.25,16).astype('f')
k = int(len(x)*.9)
def predict(a,w,v):
    z = (a@w+.5).clip(0,1)
    return z,(z[:,0]-z[:,1])@v

for epoch in range(25):
    for ids in np.array_split(rng.permutation(k),max(1,k//96)):
        a = x[ids].astype('f')
        z,p = predict(a,w,v)
        e = (p-y[ids]).clip(-1,1)/len(ids)
        dz = (e[:,None,None]*v)*((z>0)&(z<1))
        grad = a[:,0].T@dz[:,0]-a[:,1].T@dz[:,1]
        w -= .035*(grad+.003*w)
        v -= .035*(z[:,0]-z[:,1]).T@e

qw,qv = [np.clip(np.rint(t*256),-32767,32767).astype('<i2') for t in (w,v)]
_,pred = predict(x[k:],qw/256,qv/256)
print('holdout MAE cp, material vs network',100*np.abs(y[k:]).mean(),100*np.abs(pred-y[k:]).mean())
Path(sys.argv[2]).write_bytes(qw.tobytes()+qv.tobytes())
