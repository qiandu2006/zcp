# Changelog

[简体中文](CHANGELOG.zh-CN.md)

This project follows the basic structure of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and intends to use semantic versioning.

## [Unreleased]

### Added

- Dynamic task claiming, `-j` worker control, and no progress-rendering overhead on non-TTY stderr.
- Linux FICLONE attempt, `copy_file_range`, and buffered fallback.
- Relative paths, empty-directory handling, failure exits, and basic source/destination protection.
- Symlink copying in recursive trees, `-p` metadata preservation, `-n` no-clobber, and `-r/-R/-f` aliases.
- Optional per-file atomic temporary write and rename via `--atomic`.
- Hard-link relationship reconstruction for repeated source inodes.
- Linux sparse-file copying through `SEEK_DATA`/`SEEK_HOLE` extents.
- Multiple source operands targeting one destination directory.
- Target-directory, glob exclusion, update, attributes-only, remove-destination, source hard-link, and dry-run policies.
- Cooperative SIGINT/SIGTERM cancellation and cleanup of unfinished atomic temporary files.
- Linux GitHub Actions build, integration, and shell-syntax checks.
- Verified-identical `--resume` skipping, simple `~` backups, and single-worker interactive overwrite prompts.
- Linux file xattr preservation through `--preserve=xattr` and `--preserve=all`.
- Linux reflink policy through `--reflink=auto|always|never`.
- Prefix-verified partial-file resume, path-preserving `--parents`, and simple/numbered/existing backup modes.
- Explicit key/value configuration files with CLI override and `--no-config`.
- User configuration discovery and `config init/show/path` management commands.
- `-P/-H/-L` link-following policies, Linux ownership preservation, and ACL copying through xattrs.
- Explicit non-zero failure for unsupported special-file entries instead of silently omitting them.
- Integration tests, reproducible fixtures, and cp/cpx benchmark evidence.
- Open-source governance, contribution, security, and release documentation.

### Changed

- Copy, directory-creation, and worker errors are no longer silently ignored.
- Directory copies operate relative to the destination-root handle.

### Known limitations

- Full GNU cp compatibility is outside the current release scope. Special-file creation, persistent cross-process resume manifests, device-aware alias detection, and whole-tree transactions remain unavailable. `--atomic` is per regular file rather than a whole-tree transaction.
