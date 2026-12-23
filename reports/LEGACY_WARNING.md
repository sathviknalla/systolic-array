# Legacy Power & SAIF Report Warning

The following files in `reports/` are **LEGACY** and must **NOT** be cited for power reduction claims:

- `power_dense.rpt`
- `power_sparse.rpt`
- `dense.saif`
- `sparse.saif`

**Why they are invalid:**
1. They are dated **13 Sep 2026**, before the 22 Dec 2026 RTL updates (`total_cycles` fix and `GATE` parameter).
2. They compared **different workloads** (dense vs. sparse) instead of `GATE=1` vs. `GATE=0` on the **same** sparse workload.
3. The SAIF capture lasted only ~155 ns and matched only **~15%** of post-implementation nets.
4. The exact testbench used to generate those legacy SAIF files is not in the repository.

A valid power comparison requires a matched post-implementation `timesim` SAIF run (`GATE=1` vs. `GATE=0`, 0/25/50/75/90% sparsity, >=1,000 back-to-back matrices, >=90% net match rate) — see Roadmap Step 4.
