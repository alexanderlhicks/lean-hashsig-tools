# Three output lanes for batched WOTS chains

A chain step consumes 20 digest bytes. The candidates in
[ProjectFour.lean](ProjectFour.lean) and [ProjectEight.lean](ProjectEight.lean)
run all 24 Keccak rounds, keep three 64-bit words per input and zero
the other 22. Placing this projection inside the last group of rounds
lets Lean discard unused rotations and chi outputs. The next step
constructs a fresh padded block. A sponge that continues absorbing or
squeezing needs the full state.

Each module proves `permuteWideThree_eq` for every interleaved state.
[Bench.lean](Bench.lean) proves that both widths give the same packed
chain endpoints as the full-output kernels and connects the configured
width to `Chain8.batch8` with three steps. These proofs cover Lean
functions. The generated vector instructions are checked by comparing
results at runtime.

## Reproduce

From the HashSigTools root, pick an available CPU for the pinned runs.

```sh
bash experiments/simd/build.sh
bash experiments/simd/build.sh --native
taskset -c 16 .lake/build/simd/portable/bench
taskset -c 16 .lake/build/simd/native/bench
```

The build script compiles both kernels for each width with the same
vectorization settings. The native build uses the host CPU and enables
the larger eight-round body on AVX-512. Each executable forces both
widths, independent of the consumer's choice.

One timed sample runs 1,280 three-step chains in groups of eight. Each
group feeds its results into the next, cycling through 40 chain addresses.
The benchmark compares every prefix of the first cycle, then checks the
final nodes of each timed pair outside the timer. After one
warm-up pair it alternates execution order for 100 pairs.

## Measurements

These measurements predate the move to 20-byte nodes. They used 18-byte
nodes and 2,304 chains per sample.

On a shared x86-64 VM with AVX-512 and Lean 4.36.0, each build ran 16
times pinned in turn to CPUs 4, 16, 22, 25, 25, 22, 16 and 4, twice.
Times are medians of run medians in microseconds per 2,304 chains.
Savings are the median of `100 × (1 − projected / full)` within runs.
Negative values indicate a slowdown.

| Build | Width | Full µs | Three lanes µs | Savings | Three lanes faster |
| --- | ---: | ---: | ---: | ---: | ---: |
| Native | 4 | 995.33 | 1,004.63 | −0.59% | 2/16 |
| Native | 8 | 791.27 | 830.14 | −5.12% | 0/16 |
| Portable | 4 | 3,812.92 | 3,770.68 | +1.44% | 14/16 |
| Portable | 8 | 4,029.28 | 3,978.91 | +0.74% | 14/16 |

The native eight-way final group contained 217 vector rotates versus
236 for the full group, yet took longer in the chain benchmark on every
run. The portable gains are small and apply to this chain workload.
Neither consumer selects these kernels. Complete signing and verification
were outside this experiment.
