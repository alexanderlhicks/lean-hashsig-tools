# HashSigTools

Shared Lean and Python code for `lean-xmss-faster` and `lean-sphincs-faster`.

- `HashSigTools.Reference` implements Keccak-f, Keccak-256 and SHAKE256. These modules import only Init and one another.
- `HashSigTools.Fast` implements the packed permutation and the array-backed Keccak-256 and SHAKE256 sponges. `HashSigTools.Proof` proves equality to the readable functions in Init, from the lanes of one round up to the full permutation and sponge.
- [HashSigTools/Fast/README.md](HashSigTools/Fast/README.md) lists each fast function with its equality theorem, and states what the compiled executables trust. `HashSigTools.Fast.Csimp` is an opt-in `@[csimp]` substitution of the readable functions by the fast ones. `HashSigTools.Tests.Csimp` checks in the compiled IR that it takes effect.
- `HashSigTools.Runner` uses Lean's JSON and compiler modules for the line protocol, the import audit and the compiled-call check. The reference executable imports the protocol and readable hashes. The import audit runs separately and rejects fast imports from the reference graph.
- `python/hashsig_tools` provides the persistent native runner client, mutation helpers, and campaign replay and reporting. Each consumer owns its scheme's mutations, exit classification, and verifier comparator adapters.
- `hashsig_tools.native` builds the CPU-specific `fast-native`, and `hashsig_tools.linkcheck` confirms that no archive outside the Lean toolchain contributes code to an executable.
- `hashsig_tools.benchmark` times a consumer's native runner. From its `formal` directory, use `PYTHONPATH=vendor/hashsig-tools/python python3 -m hashsig_tools.benchmark --help`. The optional leanVM comparison checks the signing public key and every signature against the 0.23.0 C ABI.

Build the Lean package with `lake build`. Lake has no package dependencies here.

## Updating both consumers

Each consumer uses a Lake path dependency under `formal/vendor/hashsig-tools`. The distribution records its full Git commit in `UPSTREAM_REVISION`. The files are checked in so private-repository CI can build using its own checkout credentials. Make shared changes here first, then update both pins to the same commit.

```sh
python3 scripts/vendor.py /path/to/lean-xmss-faster/formal --rev COMMIT
python3 scripts/vendor.py /path/to/lean-sphincs-faster/formal --rev COMMIT
```

Run the same command with `--check` in place of `--rev COMMIT` to compare a consumer's files with its pin. Build, run the import guards, and replay the corpora in both consumers before committing the updates.

The shared code originated in the two signature repositories. It retains the dual MIT and Apache 2.0 licensing of their source.

[Tree8](HashSigTools/Fast/Tree8.lean) consumes two batches of WOTS leaves
per eight parent hashes. The caller can keep entire rows for a reusable
tree or select one sibling per row for a single authentication path. At
eight nodes, control returns to the scheme's small-tree code. The
[proof](HashSigTools/Proof/Tree8.lean) relates both modes to scalar parent
hashes and array lookups, given the scheme's leaf and parent addresses.

## SIMD experiment

The [three-lane benchmark](experiments/simd/README.md) checks whether
discarding unused Keccak outputs speeds up batches of three-step XMSS
chains. It builds separately from both consumers.
