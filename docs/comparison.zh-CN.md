# 兼容性与性能基准报告

[English](comparison.md) · [README](../README.zh-CN.md)

> 本文是工程证据，而不是兼容性或性能保证。结果仅适用于已记录的版本、命令、硬件、文件系统和缓存状态。

## 对比工具

| 工具 | 版本/来源 | 目录递归命令 |
| --- | --- | --- |
| GNU `cp` | coreutils 9.11 | `cp -R SOURCE DESTINATION` |
| zcp | Zig 0.16.0，ReleaseFast | `zcp SOURCE DESTINATION` |
| Rust `cpx` | crates.io 0.1.4，`11happy/cpx` | `cpx -r SOURCE DESTINATION` |

所有记录的 benchmark 均使用 `diff -qr` 验证复制内容。zcp 不保留归档元数据，因此这是普通文件内容对比，而非 `cp -a` 对比。

## 兼容性快照

| 能力 | GNU cp | zcp | cpx 0.1.4 |
| --- | --- | --- | --- |
| 普通文件 | 支持 | 支持 | 支持 |
| 递归目录 | 支持 | 支持 | 支持 |
| 动态文件并行 | 否 | 支持 | 支持 |
| reflink/CoW 选项 | 支持 | Linux `auto/always/never` | 支持 |
| 符号链接策略 | 支持 | `-P/-H/-L`，带深度保护 | 支持 |
| 硬链接保留 | 支持 | 同一源树内的重复 inode 链接 | 支持 |
| 属性 / ACL / xattr | 支持 | 权限/时间戳及 Linux 所有权/xattr/ACL | Linux 有相关选项 |
| 稀疏文件 | 支持 | Linux `SEEK_DATA`/`SEEK_HOLE` | 取决于实现 |
| 多源输入 | 支持 | 支持 | 支持 |
| 防覆盖 / 递归别名 | 支持 | `-n`、`-r/-R/-f` | 支持 |
| 目标目录 / 排除 | `-t`；无 glob 排除 | `-t`、`-e` glob | `-t`、`-e` glob |
| update / attributes-only | 支持 | `-u`、`--attributes-only` | attributes-only；无 update 参数 |
| 删除目标 / 源硬链接 | 支持 | 支持 | 支持 |
| dry-run | 不支持 | 支持 | 不支持 |
| 协作式信号取消 | 成熟信号行为 | SIGINT/SIGTERM 标志和原子临时文件清理 | 支持 |
| 交互 / 备份 | 支持 | `-i`、简单 `-b` | 支持 |
| 原子替换 / 恢复 | 无通用原子模式 | 逐文件 `--atomic`；前缀验证部分续传 | 支持部分续传 |
| 配置文件 | 不支持 | 用户/显式 key-value 文件及 `init/show/path` | TOML 及 `init/show/path` |
| 特殊文件策略 | 支持 | 明确拒绝（不会静默成功） | 有限/依平台而定 |

zcp 当前刻意不兼容 `cp -a`；兼容路线见 [design.zh-CN.md](design.zh-CN.md)。

## 已记录结果

测试机器为 AMD Ryzen 7 PRO 4750U（8 核/16 线程）、38 GiB 内存、Linux `7.1.3-arch1-2`。三种工具交替运行五次，表中为中位数。每一条记录的 TSV 状态均为 `0`，并通过内容校验。

### 最终成熟度回归（tmpfs，禁用 reflink）

实现完成后的本轮使用 GNU cp 9.11、ReleaseFast zcp（`--no-config --reflink=never`）和 cpx 0.1.4（`-r`）。禁用 zcp reflink，使实际数据传输对比更明确。

| 场景 | cp 中位数 / P95 | zcp 中位数 / P95 | cpx 中位数 / P95 | 中位数最快 |
| --- | ---: | ---: | ---: | --- |
| Small | 0.262064 / 0.295881 s | **0.115701 / 0.140413 s** | 2.633141 / 2.692570 s | zcp |
| Mixed | 0.226986 / 0.230684 s | **0.098375 / 0.103636 s** | 0.235469 / 0.242520 s | zcp |
| Large | 0.348266 / 0.357926 s | **0.341403 / 0.363975 s** | 0.392850 / 0.415415 s | zcp |

原始数据：[tmpfs v3 final TSV](../bench/results/linux-tmpfs-v3-final-2026-07-12.tsv)。45 次复制均返回状态 `0` 并通过 `diff -qr`。小文件中位数上 zcp 分别比 cp/cpx 快 2.3 倍/22.8 倍，混合场景快 2.3 倍/2.4 倍。单个 512 MiB 文件中，zcp 分别领先 cp/cpx 2.0%/15.1%；对 cp 的差距未达到 10% 发布门槛，不能证明通用单文件领先。

### tmpfs 压力工作负载

| 场景 | 数据集 | cp | zcp | cpx | 最快 |
| --- | ---: | ---: | ---: | ---: | --- |
| Small | 10,000 文件，40,960,000 B | 0.172616 s | **0.062009 s** | 2.624350 s | zcp |
| Mixed | 1,064 文件，272,531,456 B | 0.181394 s | **0.071733 s** | 0.202170 s | zcp |
| Large | 1 文件，536,870,912 B | 0.294018 s | 0.285496 s | **0.285120 s** | cpx |

原始数据：[tmpfs v2 TSV](../bench/results/linux-tmpfs-v2-stress-2026-07-12.tsv)。zcp 在 small 和 mixed 工作负载领先，但单大文件差距属于测量噪声，未达到项目 10% 的发布门槛。

### Btrfs/NVMe 压力工作负载

同一数据集在 Btrfs 工作区内复制。zcp 会尝试 FICLONE，必要时回退。

| 场景 | cp | zcp | cpx | 最快 |
| --- | ---: | ---: | ---: | --- |
| Small | 0.492220 s | **0.305275 s** | 2.926598 s | zcp |
| Mixed | 0.082041 s | **0.066192 s** | 0.087207 s | zcp |
| Large | **0.053302 s** | 0.054286 s | 0.064897 s | cp |

原始数据：[Btrfs/NVMe v2 TSV](../bench/results/linux-btrfs-v2-stress-2026-07-12.tsv)。

## 复现

```sh
sh bench/generate-fixtures.sh /tmp/zcp-fixtures
zig build -Doptimize=ReleaseFast

# cp 与 zcp
sh bench/run-local.sh /tmp/zcp-fixtures

# 加入固定 cpx 二进制
CPX_BIN=/absolute/path/to/cpx CPX_ARGS='-r' ZCP_ARGS='--no-config' \
  sh bench/run-local.sh /tmp/zcp-fixtures
```

压力 fixture：

```sh
SMALL_FILES=10000 MIXED_SMALL_FILES=1000 \
MIXED_LARGE_FILES=64 MIXED_LARGE_MIB=4 LARGE_MIB=512 \
  sh bench/generate-fixtures.sh /tmp/zcp-stress
```

使用 `DEST_ROOT` 可将 benchmark 目标放在指定文件系统。请记录 OS/内核、CPU、内存、文件系统、缓存状态、工具版本、命令、数据集、中位数/P95、CPU/RSS、错误和原始 TSV；不得比较语义不同的结果。

## 解读

zcp 已覆盖 cpx 0.1.4 的主要复制策略和配置管理范围，包括链接跟随模式、Linux 元数据、目标目录、排除、update、dry-run、交互覆盖、备份模式、parents、源硬链接、取消、reflink 控制、用户/显式配置和前缀验证部分续传。不支持的特殊文件会明确失败，不会从成功复制中消失。剩余差距是持久化续传清单和显式启用的特殊文件创建。单大文件仍无通用优势证据。
