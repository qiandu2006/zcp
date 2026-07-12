# Benchmark Protocol

[简体中文](benchmarks.zh-CN.md) · [Documentation](index.md)

## Goal

Measure equivalent regular-file copy semantics. Benchmark results are evidence for a stated workload, not a general claim that one tool is always faster.

## Tools and commands

Record exact versions and commands. The current local runner uses:

```sh
cp -R SOURCE DESTINATION
./zig-out/bin/zcp SOURCE DESTINATION
cpx -r SOURCE DESTINATION
```

Do not compare zcp with `cp -a` unless zcp implements and verifies the same metadata semantics.

## Datasets

Generate baseline fixtures:

```sh
sh bench/generate-fixtures.sh /tmp/zcp-fixtures
```

Generate a stress workload:

```sh
SMALL_FILES=10000 MIXED_SMALL_FILES=1000 \
MIXED_LARGE_FILES=64 MIXED_LARGE_MIB=4 LARGE_MIB=512 \
  sh bench/generate-fixtures.sh /tmp/zcp-stress
```

The workload should include small files, mixed file sizes, a single large file, deep paths, and failure cases. Keep generated data outside the repository.

## Procedure

1. Build a release binary: `zig build -Doptimize=ReleaseFast`.
2. Place source and destination on the filesystem under test; set `DEST_ROOT` for the runner when needed.
3. Run each tool at least five times, alternating order.
4. State whether runs are cold or warm cache. Do not mix them in one result.
5. Validate each output with `diff -qr`.
6. Save the raw TSV, commands, and machine information.

```sh
CPX_BIN=/absolute/path/to/cpx CPX_ARGS='-r' ZCP_ARGS='--no-config' DEST_ROOT=/benchmark-destination \
  sh bench/run-local.sh /tmp/zcp-stress
```

## Report fields

Include OS and kernel, CPU, memory, source/destination filesystem, storage, cache policy, tool versions, compiler options, dataset bytes/files, repetitions, median, P95, CPU time, peak RSS, error count, and validation outcome.

## Publication rule

State only what the evidence supports. The project’s target is at least a 10% median lead over the fastest fixed baseline in every publicly claimed scenario, with equivalent semantics and successful correctness checks.
