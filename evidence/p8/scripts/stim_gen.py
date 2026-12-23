#!/usr/bin/env python3
"""Generate matched deterministic sparse INT8 stimulus sets for Step 4 SAIF power sweep.
Sparsity points: 0, 25, 50, 75, 90%. 1,000 back-to-back 4x4 matrices each.
"""
import random
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parent / "stim"
OUT_DIR.mkdir(parents=True, exist_ok=True)
N = 4
K = 4
NUM_MAT = 1000
SHIFT = 4

def clamp8(x):
    return max(-128, min(127, x))

for sp in (0, 25, 50, 75, 90):
    rng = random.Random(42000 + sp)
    p_zero = sp / 100.0
    fa = (OUT_DIR / f"act_s{sp}.hex").open("w")
    fb = (OUT_DIR / f"wgt_s{sp}.hex").open("w")
    fc = (OUT_DIR / f"exp_s{sp}.hex").open("w")
    for _ in range(NUM_MAT):
        A = [[0 if rng.random() < p_zero else rng.randint(-128, 127) for _ in range(K)] for _ in range(N)]
        B = [[0 if rng.random() < p_zero else rng.randint(-128, 127) for _ in range(N)] for _ in range(K)]
        act_word = 0
        for i in range(N):
            for k in range(K):
                act_word |= (A[i][k] & 0xFF) << ((i * K + k) * 8)
        wgt_word = 0
        for j in range(N):
            for k in range(K):
                wgt_word |= (B[k][j] & 0xFF) << ((j * K + k) * 8)
        c_word = 0
        for i in range(N):
            for j in range(N):
                acc = sum(A[i][k] * B[k][j] for k in range(K))
                c_word |= (clamp8(acc >> SHIFT) & 0xFF) << ((i * N + j) * 8)
        fa.write(f"{act_word:032x}\n")
        fb.write(f"{wgt_word:032x}\n")
        fc.write(f"{c_word:032x}\n")
    fa.close(); fb.close(); fc.close()
    print(f"Generated sparsity={sp:2d}%: {NUM_MAT} matrices -> stim/*_s{sp}.hex")
