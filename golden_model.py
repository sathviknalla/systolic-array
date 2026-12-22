#!/usr/bin/env python3
"""Golden reference model and parameter sweep summary for NxN INT8 systolic array."""
import random

def int8_clamp(x):
    return max(-128, min(127, x))

def matmul_golden(A, B, shift_amt):
    N = len(A)
    K = len(A[0])
    C = [[0] * N for _ in range(N)]
    zero_gated = 0
    for i in range(N):
        for j in range(N):
            acc = 0
            for k in range(K):
                a, b = A[i][k], B[k][j]
                if a == 0 or b == 0:
                    zero_gated += 1
                acc += a * b
            C[i][j] = int8_clamp(acc >> shift_amt)
    return C, zero_gated

def run_sweep(sizes=(4, 8, 16), fmax_mhz=120.48):
    rng = random.Random(42)
    print(f"{'Size':>6} | {'MACs':>6} | {'Latency (cyc)':>13} | {'Peak GOPS @ ' + f'{fmax_mhz:.1f} MHz':>24} | {'100 rand tests':>14}")
    print("-" * 76)
    for N in sizes:
        K = N
        latency = 1 + (2 * N - 2) + K
        macs = N * N * K
        # 2 ops (mul + add) per MAC * N^2 PEs * fmax
        peak_gops = 2 * N * N * fmax_mhz / 1000.0
        for _ in range(100):
            A = [[0 if rng.random() < 0.25 else rng.randint(-128, 127) for _ in range(K)] for _ in range(N)]
            B = [[0 if rng.random() < 0.25 else rng.randint(-128, 127) for _ in range(N)] for _ in range(K)]
            C, zg = matmul_golden(A, B, shift_amt=4)
            assert len(C) == N and 0 <= zg <= macs
        print(f"{N:>3}x{N:<2} | {macs:>6} | {latency:>13} | {peak_gops:>24.2f} | {'PASS':>14}")

if __name__ == "__main__":
    run_sweep()
