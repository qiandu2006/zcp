# 基准协议

[English](benchmarks.md) · [文档索引](index.zh-CN.md)

## 目标

测量等价的普通文件复制语义。benchmark 结果是特定工作负载的证据，而不是某工具始终更快的通用主张。

## 工具与命令

记录精确版本和命令。当前本地 runner 使用：

```sh
cp -R SOURCE DESTINATION
./zig-out/bin/zcp SOURCE DESTINATION
cpx -r SOURCE DESTINATION
```

除非 zcp 已实现并验证同样的元数据语义，否则不要将 zcp 与 `cp -a` 对比。

## 数据集

生成基础 fixture：

```sh
sh bench/generate-fixtures.sh /tmp/zcp-fixtures
```

生成压力工作负载：

```sh
SMALL_FILES=10000 MIXED_SMALL_FILES=1000 \
MIXED_LARGE_FILES=64 MIXED_LARGE_MIB=4 LARGE_MIB=512 \
  sh bench/generate-fixtures.sh /tmp/zcp-stress
```

工作负载应包含小文件、混合文件大小、单个大文件、深路径和失败场景。生成数据应放在仓库外。

## 流程

1. 构建 release：`zig build -Doptimize=ReleaseFast`。
2. 将源和目标放在被测文件系统；必要时通过 `DEST_ROOT` 设置 runner 目标。
3. 每种工具至少运行五次，并交替顺序。
4. 说明冷缓存还是热缓存，不能混合。
5. 用 `diff -qr` 验证每个输出。
6. 保存原始 TSV、命令和机器信息。

```sh
CPX_BIN=/absolute/path/to/cpx CPX_ARGS='-r' ZCP_ARGS='--no-config' DEST_ROOT=/benchmark-destination \
  sh bench/run-local.sh /tmp/zcp-stress
```

## 报告字段

应包含 OS/内核、CPU、内存、源/目标文件系统、存储、缓存策略、工具版本、编译选项、数据集字节/文件数、重复次数、中位数、P95、CPU 时间、峰值 RSS、错误数和校验结果。

## 发布规则

只陈述证据支持的内容。项目目标是在每个公开主张的场景中，以等价语义和通过正确性检查为前提，比最快固定基线中位数至少快 10%。
