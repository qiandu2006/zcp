# 变更记录

[English](CHANGELOG.md)

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 的基本格式，并计划采用语义化版本。

## [Unreleased]

### Added

- 动态任务领取、`-j` worker 控制和非 TTY 无进度渲染开销；
- Linux FICLONE 尝试、`copy_file_range` 与缓冲回退；
- 相对路径、空目录处理、失败退出和基础源/目标防护；
- 递归树符号链接复制、`-p` 元数据保留、`-n` 防覆盖和 `-r/-R/-f` 别名。
- 通过 `--atomic` 提供可选的逐文件临时写入与 rename。
- 为重复源 inode 重建硬链接关系。
- 通过 `SEEK_DATA`/`SEEK_HOLE` 区间复制 Linux 稀疏文件。
- 多个源操作数复制到同一目标目录。
- target-directory、glob 排除、update、attributes-only、remove-destination、源硬链接和 dry-run 策略。
- SIGINT/SIGTERM 协作式取消与未完成原子临时文件清理。
- Linux GitHub Actions 构建、集成和 shell 语法检查。
- `--resume` 一致文件验证跳过、简单 `~` 备份和单 worker 交互覆盖提示。
- 通过 `--preserve=xattr` 和 `--preserve=all` 保留 Linux 文件 xattr。
- 通过 `--reflink=auto|always|never` 控制 Linux reflink。
- 前缀验证的部分文件续传、`--parents` 路径保留和 simple/numbered/existing 备份模式。
- 显式 key/value 配置文件、CLI 覆盖和 `--no-config`。
- 用户配置发现和 `config init/show/path` 管理命令。
- `-P/-H/-L` 链接跟随策略、Linux 所有权保留，以及通过 xattr 复制 ACL。
- 不支持的特殊文件条目明确返回非零，不再静默遗漏。
- 集成测试、可复现 fixture 和 cp/cpx benchmark 证据；
- 开源治理、贡献、安全和发布文档。

### Changed

- 不再静默忽略复制、建目录和 worker 错误；
- 目录复制改为相对目标根目录句柄执行。

### Known limitations

- 完整 GNU cp 兼容不属于当前发布范围。特殊文件创建、跨进程持久化续传清单、设备感知别名检测和整树事务仍不可用；`--atomic` 是逐普通文件能力，而非整个目录树事务。
