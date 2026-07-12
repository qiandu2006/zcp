#!/bin/sh
set -eu

# Run a small local comparison. This is evidence for one machine only, not a
# general performance claim. Generate fixtures first with generate-fixtures.sh.
ROOT=${1:-/tmp/zcp-fixtures}
ZCP=${ZCP:-./zig-out/bin/zcp}
ZCP_ARGS=${ZCP_ARGS:---no-config}
CPX_BIN=${CPX_BIN:-}
CPX_ARGS=${CPX_ARGS:-}
OUT=${OUT:-/tmp/zcp-benchmark.tsv}
DEST_ROOT=${DEST_ROOT:-/tmp}

if [ ! -x "$ZCP" ]; then
    echo "missing zcp binary: $ZCP (run zig build -Doptimize=ReleaseFast)" >&2
    exit 1
fi
mkdir -p "$DEST_ROOT"

printf 'tool\tscenario\trun\tseconds\tbytes\tfiles\tstatus\n' > "$OUT"
run_case() {
    tool=$1; scenario=$2; src=$3; dst=$4; run=$5
    rm -rf "$dst"
    start=$(date +%s.%N)
    if [ "$tool" = cp ]; then
        if cp -R "$src" "$dst" >/dev/null 2>/dev/null; then status=0; else status=$?; fi
        copied_root=$dst
    else
        # ZCP_ARGS is intentionally word-split to allow a fixed option set.
        if "$tool" $ZCP_ARGS "$src" "$dst" >/dev/null 2>/dev/null; then status=0; else status=$?; fi
        copied_root="$dst/$(basename "$src")"
    fi
    end=$(date +%s.%N)
    if [ "$status" -eq 0 ] && ! diff -qr "$src" "$copied_root" >/dev/null 2>/dev/null; then
        status=2
    fi
    seconds=$(awk -v a="$start" -v b="$end" 'BEGIN { printf "%.6f", b-a }')
    bytes=$(find "$copied_root" -type f -printf '%s\n' 2>/dev/null | awk '{n += $1} END {print n + 0}')
    files=$(find "$copied_root" -type f 2>/dev/null | wc -l | tr -d ' ')
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$tool" "$scenario" "$run" "$seconds" "$bytes" "$files" "$status" >> "$OUT"
}

for scenario in small mixed large; do
    src="$ROOT/$scenario"
    run=1
    while [ "$run" -le 5 ]; do
        run_case cp "$scenario" "$src" "$DEST_ROOT/zcp-bench-cp-$scenario" "$run"
        run_case "$ZCP" "$scenario" "$src" "$DEST_ROOT/zcp-bench-zcp-$scenario" "$run"
        if [ -n "$CPX_BIN" ] && [ -x "$CPX_BIN" ]; then
            rm -rf "$DEST_ROOT/zcp-bench-cpx-$scenario"
            start=$(date +%s.%N)
            # CPX_ARGS must be the fixed, semantically equivalent argument set
            # for the selected cpx implementation.
            if "$CPX_BIN" $CPX_ARGS "$src" "$DEST_ROOT/zcp-bench-cpx-$scenario" >/dev/null 2>/dev/null; then status=0; else status=$?; fi
            end=$(date +%s.%N)
            copied_root="$DEST_ROOT/zcp-bench-cpx-$scenario/$(basename "$src")"
            if [ "$status" -eq 0 ] && ! diff -qr "$src" "$copied_root" >/dev/null 2>/dev/null; then status=2; fi
            seconds=$(awk -v a="$start" -v b="$end" 'BEGIN { printf "%.6f", b-a }')
            bytes=$(find "$copied_root" -type f -printf '%s\n' 2>/dev/null | awk '{n += $1} END {print n + 0}')
            files=$(find "$copied_root" -type f 2>/dev/null | wc -l | tr -d ' ')
            printf 'cpx\t%s\t%s\t%s\t%s\t%s\t%s\n' "$scenario" "$run" "$seconds" "$bytes" "$files" "$status" >> "$OUT"
        fi
        run=$((run + 1))
    done
done

cat "$OUT"
