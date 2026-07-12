# zcp

[English](README.md)

`zcp` 是一个使用 Zig 实现的实验性并行复制工具，面向包含大量独立普通文件的目录树；它结合动态任务调度和平台复制 API 提升吞吐。

> zcp 仍是预发布软件，不是 GNU `cp` 的替代品。请勿将其用于唯一数据副本、归档流程或要求完整元数据保留的工作负载。

## 状态

- 要求 Zig `0.16.0`。
- 支持普通文件、递归目录、符号链接、相对/绝对路径和 `-j` worker 控制。
- Linux 依次尝试 FICLONE/reflink、`copy_file_range` 和缓冲 I/O；macOS 使用 `fcopyfile` 与回退路径。
- 成功退出表示计划内普通文件已复制完成；复制或建目录错误返回非零退出码。
- 使用 [MIT 许可证](LICENSE)。

## 构建

```sh
zig build -Doptimize=ReleaseFast
./zig-out/bin/zcp --help
```

当前尚未提供发布包，请从源码构建。

## 使用

```text
zcp [-j THREADS] <SOURCE>... <DESTINATION>
```

```sh
# 复制单个文件
zcp image.iso /backup/image.iso

# 递归复制为 /backup/project
zcp project /backup

# 限制 worker 数量
zcp -j 8 project /backup
```

目录语义固定为：`zcp SOURCE DIRECTORY` 创建 `DIRECTORY/basename(SOURCE)`。仅当 stderr 是 TTY 时显示进度，因此重定向和 benchmark 不承担进度渲染开销。

## 支持范围

当前支持：

- 普通文件和空目录的递归复制；
- 动态 worker 调度，默认 `min(2 × CPU, 32, 文件数)`；
- 相对路径、含空格路径与基础源/目标冲突检查；
- `-p` 保留普通文件权限和时间戳，`-n` 防止覆盖，`-r/-R/-f` 兼容别名；
- `--atomic` 通过同目录临时文件写入，并在成功后 rename；
- 递归目录复制时按符号链接本身复制链接。
- 同一目录复制计划中的重复源 inode 会重建为目标硬链接。
- Linux 在支持 `SEEK_DATA`/`SEEK_HOLE` 时保留稀疏文件数据/空洞区间。
- 多个源操作数会复制到最后一个目标目录中。
- `-t`、`-e`、`-u`、`--attributes-only`、`--remove-destination`、`-l` 和 `--dry-run` 复制策略。
- SIGINT/SIGTERM 协作式取消；未提交的原子临时文件会被清理。
- `--resume` 验证已有目标前缀并继续部分文件；`-b/--backup=MODE` 支持 simple、numbered、existing；`-i` 在覆盖前提示。
- `--parents` 在目标目录下保留源路径组成。
- Linux `--preserve=xattr` 复制文件扩展属性；`--preserve=all` 当前表示权限/时间戳加 xattr。
- Linux `--reflink=auto|always|never` 控制 CoW clone；`always` 不可用时失败而不回退。
- 用户配置路径 `$XDG_CONFIG_HOME/zcp/config`（或 `~/.config/zcp/config`）、显式 `--config PATH`、CLI 覆盖、`--no-config`，以及 `config init/show/path` 管理命令。
- `-P/-H/-L` 命令行链接及递归文件/目录链接策略，并带递归深度保护。
- 通过 `--preserve=ownership`、`--preserve=xattr` 或 `--preserve=all` 保留 Linux 所有权、xattr 和 ACL。
- 错误传播与非零失败退出。

当前不支持：

- GNU `cp` CLI 兼容或 `cp -a` 语义；
- 设备、FIFO、socket 等特殊文件创建；这些条目会明确返回非零，而不是静默跳过；
- 跨进程持久化续传清单和整棵目录树事务。

详见[兼容性与基准报告](docs/comparison.zh-CN.md)。

## 路线图

- **当前基线：**覆盖 cpx 0.1.4 的复制策略范围，并具备配置管理、多源复制、动态 worker、链接策略、Linux 元数据/稀疏区间和可复现 cp/cpx benchmark。
- **下一版本：**持久化续传清单、显式启用的特殊文件创建、跨平台设备感知同文件检查和自动失败注入。
- **规模化阶段：**有界遍历/复制流水线、文件大小感知 work stealing、文件系统感知并发、resume/checksum，以及 SSD/HDD/NFS 持续回归测试。
- **稳定版门槛：**明确兼容性档案、自动失败注入、受支持平台 CI、安全报告渠道和可复现发布物。

路线图表示优先级，不承诺具体日期；验收标准见 [design.zh-CN.md](docs/design.zh-CN.md)。

## 验证与基准

```sh
zig build test
sh tests/integration.sh

sh bench/generate-fixtures.sh /tmp/zcp-fixtures
zig build -Doptimize=ReleaseFast
sh bench/run-local.sh /tmp/zcp-fixtures
```

基准脚本使用 `diff -qr` 校验结果。现有证据表明，zcp 在已记录 tmpfs/Btrfs 系统的小文件和混合树场景表现优异，但对于单个 512 MiB 文件尚无稳定领先；请勿将结果推广到其他硬件或文件系统。

## 文档

- [文档索引](docs/index.zh-CN.md)
- [设计与路线图](docs/design.zh-CN.md) · [English](docs/design.md)
- [兼容性与性能基准](docs/comparison.zh-CN.md) · [English](docs/comparison.md)
- [贡献指南](CONTRIBUTING.zh-CN.md) · [English](CONTRIBUTING.md)
- [行为准则](CODE_OF_CONDUCT.zh-CN.md) · [English](CODE_OF_CONDUCT.md)
- [安全策略](SECURITY.zh-CN.md) · [English](SECURITY.md)
- [支持渠道](SUPPORT.zh-CN.md) · [English](SUPPORT.md)
- [变更记录](CHANGELOG.zh-CN.md) · [English](CHANGELOG.md)
- [发布清单](docs/release-checklist.zh-CN.md) · [English](docs/release-checklist.md)
- [治理](GOVERNANCE.zh-CN.md) · [English](GOVERNANCE.md)
- [维护者](MAINTAINERS.zh-CN.md) · [English](MAINTAINERS.md)

## 贡献

欢迎贡献。提交 PR 前请运行：

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

请阅读 [CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md) 并遵守[行为准则](CODE_OF_CONDUCT.zh-CN.md)。不要在公开 issue 中报告安全问题，请遵循 [SECURITY.zh-CN.md](SECURITY.zh-CN.md) 的流程。

## 许可证

zcp 使用 [MIT 许可证](LICENSE) 分发。
