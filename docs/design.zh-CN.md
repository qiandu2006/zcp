# zcp 设计方案 v2

[English](design.md) · [项目 README](../README.zh-CN.md)

本文是维护者设计文档，明确区分已完成基线与计划工作；路线图顺序表示优先级，不是日期或兼容性承诺。

## 目标

zcp 按以下顺序优先：

1. 成功退出表示计划内每个普通文件均成功完成。
2. 错误可观察并产生非零退出状态。
3. 大量独立普通文件的目录复制能有效使用有界并发。
4. 性能主张可复现，并限定具体工作负载和平台。

当前目标不是替代 `cp -a`。Linux 所有权、ACL/xattr 和链接跟随模式已经实现；特殊文件创建和持久化恢复仍需要独立的兼容设计。

## 当前架构

```text
CLI 和路径校验
       │
       ▼
计划器：遍历源、创建目标目录、收集文件路径
       │
       ▼
共享原子任务索引
       │
       ├── worker 0 ─┐
       ├── worker 1 ─┼── 平台复制路径 ── 结果聚合
       └── worker N ─┘          │
                                ▼
                       事件驱动 TTY 进度
```

计划器当前保留 O(N) 文件计划。worker 通过 `fetchAdd` 动态领取独立条目，避免静态分块及其长尾不均衡。下一阶段的大树设计是有界 MPMC 队列，使遍历与复制重叠，并将内存限制为队列容量。

## 复制路径

每个目标文件仅有一个写入者：

1. 打开并 stat 源文件；
2. 创建或截断目标文件；
3. Linux 依次尝试 FICLONE 和 `copy_file_range`；macOS 使用 `fcopyfile(DATA)`；
4. 快速路径不可用时回退到 256 KiB positional 缓冲 I/O；
5. 返回已复制字节数或错误。

`--atomic` 为每个普通文件使用同目录临时文件和 rename。Linux 检测到稀疏布局后使用 `SEEK_DATA`/`SEEK_HOLE`。剩余平台工作包括 Darwin 稀疏/clone API、文件系统能力缓存、目录树级中断清理和源变化检测。

## 错误与进度模型

- 复制、建目录和 worker 错误均向上传播，不再忽略。
- 某个文件失败后 worker 可继续完成独立任务，但最终任意任务失败都会返回 `error.CopyFailed`。
- 进度分别记录成功文件、失败文件和成功字节数。
- 仅在 stderr 为 TTY 时渲染进度。worker 通过 semaphore 通知，无固定轮询延迟。
- 通过 `defer` 通知完成，因此提前返回不会遗留进度线程。

## 当前语义与边界

- 目录源使用 `zcp SOURCE DIRECTORY` 时创建 `DIRECTORY/basename(SOURCE)`。
- 接受相对和绝对源路径。
- 拒绝词法相同的源/目标路径与源目录内的目标。
- 复制普通文件、目录、符号链接和重复 inode 硬链接；不支持的特殊条目明确返回非零，避免静默丢失。
- `-p` 保留普通文件权限和时间戳；Linux 所有权及 xattr/ACL 保留需显式启用。
- `--atomic` 在同目录 rename 具备原子语义的平台上逐文件原子提交；SIGINT/SIGTERM 会清理未提交临时文件，但整个目录树不是事务。

## 验证

必须运行：

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

集成测试覆盖相对路径、空/深目录、单文件、含空格路径、源不存在、非法目标、自复制、目标位于源内和目标类型冲突。

## 路线图

### 已完成的 v2 实现基线

- 动态原子任务领取与单任务内联执行；
- 多源输入、相对路径、空目录和非零复制失败；
- 递归符号链接复制与重复 inode 硬链接重建；
- `-p` 普通文件权限/时间戳、`-n` 防覆盖和 `--atomic` 逐文件提交；
- Linux FICLONE、`copy_file_range`、稀疏区间复制和缓冲回退；
- 集成测试与可复现 cp/cpx benchmark 数据集。
- target-directory、glob 排除、update、attributes-only、remove-destination、源硬链接和 dry-run 策略；
- SIGINT/SIGTERM 协作式取消与原子临时文件清理；
- Linux GitHub Actions 构建和集成检查。
- 前缀验证部分续传、simple/numbered/existing 备份、`--parents` 和串行交互覆盖。
- 显式配置加载和确定性的 CLI 优先级。
- 使用文件描述符 syscall 保留 Linux 文件 xattr。
- `-P/-H/-L` 链接策略、Linux 所有权/ACL 保留、用户配置发现和 `config init/show/path`。
- FIFO、设备、socket 等不支持的特殊条目明确失败。

### 下一版本：安全与兼容

- 跨调用持久化 resume 清单/checksum 和源变化检测；
- 跨平台设备感知同 inode 检查（Linux 已比较设备号和 inode）；
- FIFO、设备和其他特殊文件的显式启用创建语义；
- 自动化 ENOSPC、权限、中断和竞态测试。

### 规模化阶段

- 有界 MPMC 队列与遍历/复制重叠；
- 文件大小感知队列、work stealing 和文件系统感知并发；
- 带有明确持久化状态格式的 resume/checksum；
- Darwin clone/稀疏路径与所有受支持平台的能力缓存；
- tmpfs、SSD、HDD、NFS 持续性能回归。

### 稳定版门槛

- 版本化兼容性档案和迁移策略；
- 受支持平台 CI、fuzz/property 测试和失败注入；
- 私密漏洞报告、明确维护者、签名/校验发布物和可复现 release notes。

## 性能发布规则

不能根据单次 benchmark 宣称 zcp 普遍更快。公开主张需要：与固定 cp/cpx 版本等价语义、所有正确性检查通过、至少五次重复、原始数据、环境信息、中位数/P95，以及明确的工作负载和文件系统。发布目标是在每个被宣称场景比最快基线快 10%。
