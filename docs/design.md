# zcp Design v2

[简体中文](design.zh-CN.md) · [Project README](../README.md)

This is a maintainer design document. It distinguishes the completed baseline from planned work; roadmap ordering is a priority statement, not a date or compatibility promise.

## Goals

zcp prioritizes this order:

1. A successful exit means every planned regular file completed successfully.
2. Errors are observable and produce a non-zero exit status.
3. Directory copies with many independent regular files use bounded parallelism efficiently.
4. Performance claims are reproducible and scoped to a defined workload and platform.

The current goal is not to replace `cp -a`. Linux ownership, ACL/xattr, and link-following modes are implemented; special-file creation and persistent recovery still need separate compatible designs.

## Current architecture

```text
CLI and path validation
          │
          ▼
Planner: walk source, create destination directories, collect file paths
          │
          ▼
Shared atomic task index
          │
          ├── worker 0 ─┐
          ├── worker 1 ─┼── platform copy path ── result aggregation
          └── worker N ─┘                 │
                                          ▼
                             event-driven TTY progress
```

The planner currently retains an O(N) file plan. Workers dynamically claim independent entries through `fetchAdd`, avoiding static chunks and their long-tail imbalance. The next large-tree design is a bounded MPMC queue that overlaps walking and copying and limits memory to queue capacity.

## Copy path

Each destination file has a single writer:

1. Open and stat the source file.
2. Create or truncate the destination file.
3. On Linux, attempt FICLONE, then use `copy_file_range`; on macOS use `fcopyfile(DATA)`.
4. Fall back to 256 KiB positional buffered I/O when the fast path is unavailable.
5. Return copied bytes or an error.

`--atomic` uses a same-directory temporary file and rename for each regular file. Linux uses `SEEK_DATA`/`SEEK_HOLE` when a sparse layout is detected. Remaining platform work includes Darwin sparse/clone APIs, filesystem capability caching, tree-wide interruption cleanup, and source-change detection.

## Error and progress model

- Copy, directory-creation, and worker errors are propagated rather than ignored.
- Workers may finish independent work after a per-file failure, but the final result is `error.CopyFailed` if any task failed.
- Progress tracks successful files, failed files, and successful bytes separately.
- Progress is rendered only on TTY stderr. Workers signal it through a semaphore; there is no fixed polling delay.
- Completion is signaled with `defer`, so an early return cannot strand the progress thread.

## Current semantics and boundaries

- `zcp SOURCE DIRECTORY` creates `DIRECTORY/basename(SOURCE)` for a directory source.
- Relative and absolute source paths are accepted.
- Lexically identical source/destination paths and destinations under the source tree are rejected.
- Regular files, directories, symlinks, and repeated-inode hard links are copied. Unsupported special entries produce a non-zero error rather than silent data loss.
- `-p` preserves regular-file permissions and timestamps. Linux ownership and xattr/ACL preservation are opt-in.
- `--atomic` commits individual regular files atomically where same-directory rename is atomic; SIGINT/SIGTERM cleans uncommitted temporary files, but the whole tree is not a transaction.

## Validation

Required local checks:

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

The integration suite covers relative paths, empty/deep directories, single files, paths with spaces, missing sources, invalid destinations, self-copy, destination-inside-source, and destination type conflicts.

## Roadmap

### Completed v2 implementation baseline

- Dynamic atomic task claiming and single-task inline execution.
- Multi-source input, relative paths, empty directories, and non-zero copy failures.
- Recursive symlink copying and repeated-inode hard-link reconstruction.
- `-p` regular-file mode/timestamps, `-n` no-clobber, and `--atomic` per-file commit.
- Linux FICLONE, `copy_file_range`, sparse extent copying, and buffered fallback.
- Integration coverage and reproducible cp/cpx benchmark datasets.
- Target-directory, glob exclusion, update, attributes-only, remove-destination, source hard-link, and dry-run policies.
- SIGINT/SIGTERM cooperative cancellation with atomic temporary-file cleanup.
- Linux GitHub Actions build and integration checks.
- Prefix-verified partial resume, simple/numbered/existing backup, `--parents`, and serialized interactive overwrite.
- Explicit configuration loading with deterministic CLI precedence.
- Linux file xattr preservation using descriptor-based syscalls.
- `-P/-H/-L` link policies, Linux ownership/ACL preservation, user configuration discovery, and `config init/show/path`.
- Explicit failure for unsupported FIFOs, devices, sockets, and other special entries.

### Next release: safety and compatibility

- Persistent resume manifests/checksums and source-change detection across invocations.
- Cross-platform device-aware same-inode checks (Linux already compares device and inode).
- Explicit opt-in creation semantics for FIFOs, devices, and other special files.
- Automated ENOSPC, permission, interruption, and race-condition tests.

### Scale phase

- Bounded MPMC queue with walking and copying overlapped.
- Size-aware queues, work stealing, and filesystem-aware concurrency.
- Resume/checksum with a documented persistent state format.
- Darwin clone/sparse paths and capability caching on all supported platforms.
- Continuous performance regression for tmpfs, SSD, HDD, and NFS.

### Stable release gate

- A versioned compatibility profile and migration policy.
- Supported-platform CI, fuzz/property tests, and failure injection.
- Private vulnerability reporting, named maintainers, signed/checksummed artifacts, and reproducible release notes.

## Performance publication rule

Do not claim that zcp is generally faster from one benchmark. A public claim requires equivalent semantics against fixed cp/cpx versions, all correctness checks passing, at least five repetitions, raw data, environment details, median/P95, and a clearly stated workload and filesystem. The release target is a 10% lead over the fastest baseline in every claimed scenario.
