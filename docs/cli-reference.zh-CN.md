# CLI 参考

[English](cli-reference.md) · [文档索引](index.zh-CN.md)

## 概要

```text
zcp [-j THREADS] <SOURCE>... <DESTINATION>
```

`zcp --help` 输出用法摘要。

配置管理使用 `zcp config <init|show|path> [--config PATH] [--force]`。

## 参数

| 参数 | 含义 |
| --- | --- |
| `SOURCE` | 一个或多个普通文件或目录树，接受相对和绝对路径。 |
| `DESTINATION` | 文件源的目标文件，或目录源的目标父目录。 |

目录源使用 `zcp SOURCE DESTINATION` 时会创建 `DESTINATION/basename(SOURCE)`。多个源会按 basename 复制到最后一个目标目录；basename 冲突按命令行顺序处理，并受所选覆盖策略控制。

## 选项

| 选项 | 含义 |
| --- | --- |
| `-j THREADS` | 使用正整数 worker 数。默认值为 `min(2 × CPU 数, 32, 文件数)`。 |
| `-t DIR`、`--target-directory DIR` | 将所有源操作数复制到 `DIR`。 |
| `-e GLOB`、`--exclude GLOB` | 排除匹配的相对路径；可重复指定，支持 `*` 和 `?`。 |
| `-p` | 保留普通文件权限和访问/修改时间戳。 |
| `--preserve=xattr` | 在 Linux 上同时复制文件扩展属性；`--preserve=all` 当前选择权限/时间戳加 xattr。 |
| `--reflink=auto\|always\|never` | 控制 Linux CoW clone；`auto` 可回退，`always` 强制成功，`never` 跳过 FICLONE。 |
| `-n` | 不覆盖已有目标；冲突时返回非零。 |
| `-u`、`--update` | 当目标修改时间不早于源时跳过。 |
| `-f` | 显式选择默认的覆盖行为。 |
| `-r`、`-R` | 接受递归复制兼容别名；目录源默认递归。 |
| `--atomic` | 普通文件先写入同目录 `.zcp-tmp` 文件，成功后 rename。 |
| `--attributes-only` | 不复制数据，只创建/截断目标并保留受支持属性。 |
| `--remove-destination` | 创建新文件前删除已有目标条目。 |
| `-l`、`--link` | 创建指向源文件的目标硬链接，而非复制数据。 |
| `--dry-run` | 只打印计划路径，不创建目标条目。 |
| `--resume` | 逐字节验证已有目标前缀；一致文件跳过，部分文件从目标长度继续。 |
| `-b`、`--backup[=MODE]` | 覆盖前备份；模式为 `simple`、`numbered`、`existing`、`none`，裸 `-b` 使用 `existing`。 |
| `-i`、`--interactive` | 覆盖前提示；交互模式使用单 worker。 |
| `--parents` | 在目标目录下保留源路径组成。 |
| `-P` | 保留命令行和递归符号链接。 |
| `-H` | 跟随命令行符号链接，同时保留递归符号链接；这是默认值。 |
| `-L` | 跟随命令行及递归文件/目录符号链接；目录遍历带深度保护。 |
| `--preserve=ownership` | 保留 Linux uid/gid；权限不足时可能失败。 |
| `--config PATH` | 在命令行选项前加载显式配置文件；否则在用户配置存在时自动加载。 |
| `--no-config` | 禁用所有配置加载，用于可复现命令。 |

## 配置文件

用户配置位于 `$XDG_CONFIG_HOME/zcp/config`，回退到 `~/.config/zcp/config`。配置文件是 UTF-8 文本，每行一个 `key=value`；忽略空行和 `#` 注释。支持 `jobs`、`preserve`、`xattrs`、`atomic`、`no_clobber`、`update`、`resume`、`dry_run` 和 `reflink`（`auto`、`always`、`never`）。命令行在配置后应用，因此优先级更高。

`config init` 创建默认配置且不覆盖已有文件，`--force` 可强制替换；`config show` 输出所选配置内容或内置默认值；`config path` 输出选定路径。三个命令均接受 `--config PATH`。

当前不接受其他 GNU `cp` 选项。

## 退出状态与诊断

`0` 表示计划内普通文件均已完成复制。源访问、建目录或单个文件复制失败均返回非零。诊断写入 stderr；只有 stderr 为 TTY 时才显示进度。

## 重要限制

zcp 当前复制普通文件、目录、符号链接及同一目录复制计划中的重复 inode 硬链接关系；Linux 所有权和 xattr/ACL 元数据需显式启用。不支持的特殊条目会明确失败。`--atomic` 逐个普通文件生效，并非整个目录树事务。自动化前请阅读 [README](../README.zh-CN.md)。
