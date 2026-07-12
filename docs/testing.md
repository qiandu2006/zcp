# Testing and Verification

[简体中文](testing.zh-CN.md) · [Documentation](index.md)

## Required checks

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

`zig build test` currently validates compilation and Zig test registration. The shell integration suite provides the behavior coverage.

## Integration coverage

The integration suite verifies content and exit status for:

- relative paths and names containing spaces;
- regular files, empty directories, and nested directories;
- missing sources and invalid destination parents;
- self-copy and a destination under the source tree;
- hard-link aliases of the source, without truncating the shared inode;
- destination type conflicts.
- recursive symlink preservation;
- repeated-inode hard-link reconstruction;
- `-p` permissions, `-n` no-clobber, and successful `--atomic` cleanup.
- sparse-file content and allocated-block preservation on Linux.
- multiple file sources copied into one destination directory.
- target-directory, glob exclusion, update, attributes-only, source hard-link, and dry-run behavior;
- remove-destination safety when the old destination is a symlink.
- identical and partial-prefix resume, simple/numbered/existing backup retention, `--parents`, and interactive yes/no overwrite behavior.
- Linux user xattr preservation when `setfattr`/`getfattr` are available.
- default/explicit config loading, `--no-config`, and `config init/show/path` management.
- Linux ownership and ACL preservation when the host tools/filesystem support verification.
- `-P/-H/-L` command-line and recursive symlink behavior, including directory links.
- explicit failure rather than silent success for an unsupported FIFO.
- manual cross-filesystem SIGTERM cancellation with `--atomic --reflink=never`, requiring a non-zero exit and no destination or `.zcp-tmp` residue.

## Manual failure testing

Before a release, also test a permission-denied destination, low-space destination, and interruption. These paths are not yet fully automated because they require platform-specific setup. Record the command, filesystem, exit code, and resulting destination state.

## Correctness rule

For ordinary-file benchmarks, compare directory trees with `diff -qr`. Existing tests additionally check mode, timestamps, ownership, optional ACL/xattr, symlink targets, hard-link inode equality, and sparse allocation.
