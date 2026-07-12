#!/bin/sh
set -eu

# Generate deterministic, disposable benchmark data.
# Usage: ./bench/generate-fixtures.sh [output-dir]
ROOT=${1:-/tmp/zcp-fixtures}
SMALL_FILES=${SMALL_FILES:-5000}
MIXED_SMALL_FILES=${MIXED_SMALL_FILES:-500}
MIXED_LARGE_FILES=${MIXED_LARGE_FILES:-20}
MIXED_LARGE_MIB=${MIXED_LARGE_MIB:-1}
LARGE_MIB=${LARGE_MIB:-64}
case "$ROOT" in
    ''|/|/tmp) echo "refusing unsafe output directory: $ROOT" >&2; exit 2 ;;
esac
rm -rf "$ROOT"
mkdir -p "$ROOT/small" "$ROOT/mixed/nested/deeper" "$ROOT/large"
dd if=/dev/zero of="$ROOT/.payload-4KiB" bs=4096 count=1 status=none

i=0
while [ "$i" -lt 100 ]; do
    mkdir -p "$ROOT/small/$(printf '%02d' "$i")"
    i=$((i + 1))
done

# Small-file metadata workload, 4 KiB each.
i=0
while [ "$i" -lt "$SMALL_FILES" ]; do
    d="$ROOT/small/$(printf '%02d' $((i % 100)))"
    cp "$ROOT/.payload-4KiB" "$d/file-$(printf '%05d' "$i")"
    i=$((i + 1))
done

# Mixed workload: configurable small and medium files.
i=0
while [ "$i" -lt "$MIXED_SMALL_FILES" ]; do
    cp "$ROOT/.payload-4KiB" "$ROOT/mixed/file-$(printf '%05d' "$i")"
    i=$((i + 1))
done
i=0
while [ "$i" -lt "$MIXED_LARGE_FILES" ]; do
    dd if=/dev/zero of="$ROOT/mixed/nested/deeper/blob-$(printf '%04d' "$i")" bs=1M count="$MIXED_LARGE_MIB" status=none
    i=$((i + 1))
done

# Large sequential workload.
dd if=/dev/zero of="$ROOT/large/blob-${LARGE_MIB}MiB" bs=1M count="$LARGE_MIB" status=none
rm -f "$ROOT/.payload-4KiB"

printf 'fixtures=%s\n' "$ROOT"
du -sh "$ROOT"/*
