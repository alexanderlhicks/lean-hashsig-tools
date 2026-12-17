#!/usr/bin/env bash
# Build the standalone benchmark without changing either consumer or Lake's objects.
set -euo pipefail
cd "$(dirname "$0")/../.."
if (( $# > 1 )) || [[ $# == 1 && $1 != --native ]]; then
    echo "Usage: bash $0 [--native]" >&2
    exit 2
fi
lake build HashSigTools:static
src=experiments/simd
ir=.lake/build/ir/HashSigTools/Fast
slp=(-mllvm -slp-threshold=-1000 -mllvm -slp-recursion-max-depth=24)
tune=()
inline=()
mode=portable
if [[ ${1:-} == --native ]]; then
    mode=native
    tune=(-march=native)
    if [[ $(uname -m) == x86_64 ]]; then
        macros=$("$(lean --print-prefix)/bin/clang" -march=native -dM -E -x c - < /dev/null)
        if [[ $macros == *__AVX512F__* ]]; then inline=(-Dcompiler.small=50000); fi
    else
        tune=(-mcpu=native)
    fi
fi
out=.lake/build/simd/$mode
mkdir -p "$out"
export LEAN_PATH="$out:$(lake env printenv LEAN_PATH)"
objects=()
for k in Four Eight; do
    flags=("${slp[@]}" "${tune[@]}")
    opts=()
    if [[ $mode == native && $(uname -m) == x86_64 ]]; then
        width=256
        if [[ $k == Eight ]]; then width=512; opts=("${inline[@]}"); fi
        flags+=("-mprefer-vector-width=$width")
    fi
    # Compile both methods with the same inlining and vectorization settings.
    c=$ir/$k.c
    if (( ${#opts[@]} )); then
        c=$out/$k.c
        lean --setup="$ir/$k.setup.json" "${opts[@]}" -c "$c" "HashSigTools/Fast/$k.lean"
    fi
    lean -R "$src" "${opts[@]}" -o "$out/Project$k.olean" -c "$out/Project$k.c" "$src/Project$k.lean"
    for file in "$c" "$out/Project$k.c"; do
        obj=$out/$(basename "$file").o
        leanc -c "$file" -o "$obj" -O3 -DNDEBUG -DLEAN_EXPORTING -fPIC -ffunction-sections -fdata-sections "${flags[@]}"
        objects+=("$obj")
    done
done
lean -R "$src" -c "$out/Bench.c" "$src/Bench.lean"
leanc -O3 -DNDEBUG -o "$out/bench" "$out/Bench.c" "${objects[@]}" .lake/build/lib/libhashsigTools_HashSigTools.a
