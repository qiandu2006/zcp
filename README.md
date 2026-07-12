# zcp

[简体中文](README.zh-CN.md)

`zcp` is an experimental parallel copy tool written in Zig. It targets directory trees containing many independent regular files and combines dynamic task scheduling with platform copy APIs.

> zcp is pre-release software. It is not a GNU `cp` replacement and must not be used for the only copy of data, archival workflows, or workloads that require full metadata preservation.

## Status

- Requires Zig `0.16.0`.
- Supports regular files, recursive directories, symlinks, relative and absolute paths, and `-j` worker control.
- Linux uses FICLONE/reflink when available, then `copy_file_range`, then buffered I/O; macOS uses `fcopyfile` with a fallback path.
- A successful exit code means the planned regular-file copies completed; copy and directory-creation errors produce a non-zero exit code.
- Licensed under the [MIT License](LICENSE).

## Build

```sh
zig build -Doptimize=ReleaseFast
./zig-out/bin/zcp --help
```

No release packages are available yet; build zcp from source.

## Usage

```text
zcp [-j THREADS] <SOURCE>... <DESTINATION>
```

```sh
# Copy one file
zcp image.iso /backup/image.iso

# Recursively copy project into /backup/project
zcp project /backup

# Limit copy workers
zcp -j 8 project /backup
```

For directory sources, `zcp SOURCE DIRECTORY` creates `DIRECTORY/basename(SOURCE)`. Progress is rendered only when stderr is a TTY, so redirected and benchmark runs do not pay a progress-rendering cost.

## Supported scope

Supported today:

- Recursive copying of regular files and empty directories.
- Dynamic worker scheduling; the default is `min(2 × CPU, 32, file count)`.
- Relative paths, paths containing spaces, and basic source/destination conflict checks.
- `-p` for regular-file permissions and timestamps; `-n` for no-clobber copies; `-r/-R/-f` compatibility aliases.
- `--atomic` writes regular files through a same-directory temporary file and renames on success.
- Symlinks are copied as symlinks during recursive directory copies.
- Repeated source inodes are recreated as destination hard links within one directory-copy plan.
- Linux sparse files preserve data/hole ranges when `SEEK_DATA`/`SEEK_HOLE` is available.
- Multiple source operands copy into the final destination directory.
- `-t`, `-e`, `-u`, `--attributes-only`, `--remove-destination`, `-l`, and `--dry-run` copy policies.
- SIGINT/SIGTERM cooperative cancellation; unfinished atomic temporary files are cleaned up.
- `--resume` verifies an existing destination prefix and continues a partial file; `-b/--backup=MODE` supports simple, numbered, and existing policies; `-i` prompts before overwrite.
- `--parents` preserves source path components under a target directory.
- Linux `--preserve=xattr` copies file extended attributes; `--preserve=all` currently means mode/timestamps plus xattrs.
- Linux `--reflink=auto|always|never` controls CoW cloning; `always` fails instead of falling back.
- User configuration at `$XDG_CONFIG_HOME/zcp/config` (or `~/.config/zcp/config`), explicit `--config PATH`, CLI override, `--no-config`, and `config init/show/path` management commands.
- `-P/-H/-L` symlink policies for command-line links and recursive file/directory links, with a recursion-depth guard.
- Linux ownership, xattr, and ACL preservation through `--preserve=ownership`, `--preserve=xattr`, or `--preserve=all`.
- Error propagation and non-zero failure exits.

Not supported yet:

- GNU `cp` CLI compatibility or `cp -a` semantics.
- Device, FIFO, socket, and other special-file creation. These entries are rejected with a non-zero exit instead of being silently skipped.
- Persistent cross-process resume manifests and whole-tree transactions.

See the [compatibility and benchmark report](docs/comparison.md) for the detailed matrix.

## Roadmap

- **Current baseline:** the cpx 0.1.4 copy-policy surface, configuration management, multi-source copying, dynamic workers, link policies, Linux metadata and sparse extents, and reproducible cp/cpx benchmarks.
- **Next release:** persistent resume manifests, opt-in special-file creation, cross-platform device-aware same-file checks, and automated failure injection.
- **Scale phase:** bounded walk/copy pipeline, size-aware work stealing, filesystem-aware concurrency, resume/checksum, and continuous SSD/HDD/NFS regression tests.
- **Stable release gate:** documented compatibility profile, automated failure injection, supported-platform CI, security reporting, and repeatable release artifacts.

The roadmap describes priorities rather than promised dates. See [design.md](docs/design.md) for acceptance criteria.

## Verify and benchmark

```sh
zig build test
sh tests/integration.sh

sh bench/generate-fixtures.sh /tmp/zcp-fixtures
zig build -Doptimize=ReleaseFast
sh bench/run-local.sh /tmp/zcp-fixtures
```

The benchmark runner validates each result with `diff -qr`. Current evidence shows strong results for small-file and mixed-tree workloads on the recorded tmpfs/Btrfs systems, but no stable lead for a single 512 MiB file. Do not generalize those results to other hardware or filesystems.

## Documentation

- [Documentation index](docs/index.md)
- [Design and roadmap](docs/design.md) · [中文](docs/design.zh-CN.md)
- [Compatibility and benchmarks](docs/comparison.md) · [中文](docs/comparison.zh-CN.md)
- [Contributing](CONTRIBUTING.md) · [中文](CONTRIBUTING.zh-CN.md)
- [Code of Conduct](CODE_OF_CONDUCT.md) · [中文](CODE_OF_CONDUCT.zh-CN.md)
- [Security policy](SECURITY.md) · [中文](SECURITY.zh-CN.md)
- [Support](SUPPORT.md) · [中文](SUPPORT.zh-CN.md)
- [Changelog](CHANGELOG.md) · [中文](CHANGELOG.zh-CN.md)
- [Release checklist](docs/release-checklist.md) · [中文](docs/release-checklist.zh-CN.md)
- [Governance](GOVERNANCE.md) · [中文](GOVERNANCE.zh-CN.md)
- [Maintainers](MAINTAINERS.md) · [中文](MAINTAINERS.zh-CN.md)

## Contributing

Contributions are welcome. Before opening a pull request, run:

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

Read [CONTRIBUTING.md](CONTRIBUTING.md) and follow the [Code of Conduct](CODE_OF_CONDUCT.md). Do not report security issues in public issues; use the process in [SECURITY.md](SECURITY.md).

## License

zcp is distributed under the [MIT License](LICENSE).
