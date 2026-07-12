# 测试与验证

[English](testing.md) · [文档索引](index.zh-CN.md)

## 必需检查

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

`zig build test` 当前验证编译和 Zig 测试注册；行为覆盖由 shell 集成测试提供。

## 集成测试覆盖

集成测试验证以下内容的内容与退出状态：

- 相对路径和包含空格的名称；
- 普通文件、空目录和嵌套目录；
- 源不存在和非法目标父目录；
- 自复制和目标位于源树内；
- 源文件硬链接别名检测，且不会截断共享 inode；
- 目标类型冲突。
- 递归符号链接保留；
- 重复 inode 硬链接重建；
- `-p` 权限、`-n` 防覆盖和成功 `--atomic` 清理。
- Linux 稀疏文件内容和已分配块保留。
- 多个文件源复制到同一目标目录。
- target-directory、glob 排除、update、attributes-only、源硬链接和 dry-run 行为；
- 旧目标为符号链接时的 remove-destination 安全性。
- 一致/部分前缀续传、simple/numbered/existing 备份保留、`--parents` 和交互式 yes/no 覆盖行为。
- `setfattr`/`getfattr` 可用时的 Linux user xattr 保留。
- 默认/显式配置加载、`--no-config` 和 `config init/show/path` 管理。
- 主机工具和文件系统支持验证时的 Linux 所有权与 ACL 保留。
- `-P/-H/-L` 命令行及递归符号链接行为，包括目录链接。
- 遇到不支持的 FIFO 时明确失败，而非静默成功。
- 手动跨文件系统 SIGTERM 取消（`--atomic --reflink=never`），要求非零退出且目标和 `.zcp-tmp` 均无残留。

## 手动失败测试

发布前还应测试无权限目标、空间不足目标和中断。这些路径需要平台相关的设置，尚未完全自动化。请记录命令、文件系统、退出码和目标状态。

## 正确性规则

普通文件 benchmark 应使用 `diff -qr` 对比目录树。现有测试还检查权限、时间戳、所有权、可选 ACL/xattr、符号链接目标、硬链接 inode 相等和稀疏分配。
