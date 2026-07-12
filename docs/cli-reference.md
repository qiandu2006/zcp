# CLI Reference

[简体中文](cli-reference.zh-CN.md) · [Documentation](index.md)

## Synopsis

```text
zcp [-j THREADS] <SOURCE>... <DESTINATION>
```

`zcp --help` prints the usage summary.

Configuration management uses `zcp config <init|show|path> [--config PATH] [--force]`.

## Arguments

| Argument | Meaning |
| --- | --- |
| `SOURCE` | One or more regular files or directory trees. Relative and absolute paths are accepted. |
| `DESTINATION` | Target file for a file source, or destination parent directory for a directory source. |

For a directory source, `zcp SOURCE DESTINATION` creates `DESTINATION/basename(SOURCE)`. With multiple sources, every source is copied under the final destination directory using its basename. Basename collisions are processed in command-line order and remain subject to the selected overwrite policy.

## Options

| Option | Meaning |
| --- | --- |
| `-j THREADS` | Use a positive integer worker count. The default is `min(2 × CPU count, 32, file count)`. |
| `-t DIR`, `--target-directory DIR` | Copy every source operand into `DIR`. |
| `-e GLOB`, `--exclude GLOB` | Exclude matching relative paths; repeat for multiple patterns. `*` and `?` are supported. |
| `-p` | Preserve regular-file permissions and access/modify timestamps. |
| `--preserve=xattr` | On Linux, also copy file extended attributes. `--preserve=all` currently selects mode/timestamps plus xattrs. |
| `--reflink=auto\|always\|never` | Control Linux CoW cloning. `auto` falls back, `always` requires a clone, and `never` skips FICLONE. |
| `-n` | Do not overwrite an existing destination; a conflict returns non-zero. |
| `-u`, `--update` | Skip when the destination modification time is not older than the source. |
| `-f` | Explicitly select the default overwrite behavior. |
| `-r`, `-R` | Accepted recursive-copy compatibility aliases; directory sources are recursive by default. |
| `--atomic` | Write regular files to a same-directory `.zcp-tmp` file and rename on success. |
| `--attributes-only` | Create/truncate the destination and preserve supported attributes without copying data. |
| `--remove-destination` | Remove an existing destination entry before creating the new file. |
| `-l`, `--link` | Create destination hard links to source files instead of copying data. |
| `--dry-run` | Print planned paths without creating destination entries. |
| `--resume` | Verify the existing destination as a byte-for-byte source prefix; skip identical files or continue from the destination length. |
| `-b`, `--backup[=MODE]` | Backup before replacement. Modes: `simple`, `numbered`, `existing`, `none`; bare `-b` uses `existing`. |
| `-i`, `--interactive` | Prompt before overwriting; interactive mode uses one worker. |
| `--parents` | Preserve source path components under a target directory. |
| `-P` | Preserve command-line and recursive symlinks. |
| `-H` | Dereference command-line symlinks, while preserving recursive symlinks. This is the default. |
| `-L` | Dereference command-line and recursive file/directory symlinks; directory traversal has a depth guard. |
| `--preserve=ownership` | Preserve Linux uid/gid; this can fail without sufficient permission. |
| `--config PATH` | Load an explicit configuration file before CLI options. Otherwise the user configuration is loaded when present. |
| `--no-config` | Disable all configuration loading; useful for reproducible commands. |

## Configuration file

The user file is `$XDG_CONFIG_HOME/zcp/config`, falling back to `~/.config/zcp/config`. The file is UTF-8 text with one `key=value` pair per line. Blank lines and `#` comments are ignored. Supported keys are `jobs`, `preserve`, `xattrs`, `atomic`, `no_clobber`, `update`, `resume`, `dry_run`, and `reflink` (`auto`, `always`, or `never`). CLI options are applied after the file and therefore take precedence.

`config init` creates a documented default without replacing an existing file; add `--force` to replace it. `config show` prints the selected file contents or built-in defaults, and `config path` prints the selected location. Each command accepts `--config PATH`.

No other GNU `cp` options are accepted at present.

## Exit status and diagnostics

`0` means all planned regular-file copies completed. Any source access, directory creation, or per-file copy failure results in a non-zero exit. Diagnostics are written to stderr. A progress display is rendered only when stderr is a TTY.

## Important limitations

zcp copies regular files, directories, symlinks, and repeated-inode hard-link relationships within one directory-copy plan. Linux ownership and xattr/ACL metadata are opt-in. Unsupported special entries fail explicitly. `--atomic` applies per regular file, not to the directory tree as one transaction. See [README](../README.md) before using zcp in automation.
