# Contributing to zcp

[简体中文](CONTRIBUTING.zh-CN.md)

Thanks for your interest in zcp. This is pre-release copy software: correctness, testability, and reproducible performance take priority over adding concurrency.

## Before you start

1. Read the [README](README.md), [design](docs/design.md), and open issues.
2. Open an issue before substantial work. Describe semantics, tests, and expected performance impact.
3. Keep each pull request focused and reviewable.

## Local setup

- Zig `0.16.0`
- POSIX shell for integration and benchmark scripts
- Linux or macOS; Linux currently has the broadest fast-path coverage

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

If the global Zig cache is not writable:

```sh
ZIG_GLOBAL_CACHE_DIR=/tmp/zcp-zig-cache zig build test
```

## Code and test requirements

- Never silently discard I/O, directory-creation, or thread errors.
- Update CLI help, README, design documentation, and integration tests when copy semantics change.
- Add non-zero-exit and destination-state coverage for every new failure path.
- Treat paths as bytes; do not assume UTF-8.
- Do not commit generated fixtures, build output, private paths, credentials, or machine caches.

## Performance changes

Performance pull requests must include the commands, OS/kernel, CPU, memory, filesystem, cache state, Zig version, optimization mode, dataset, repetitions, median/P95, and correctness validation. Compare equivalent semantics with `cp` and a fixed `cpx` version where applicable. A single warm-cache result is not a general performance claim.

## Pull requests

Use the pull-request template. State user-visible changes, validation performed, and performance impact. By submitting a contribution, you agree that it may be distributed under the [MIT License](LICENSE).
