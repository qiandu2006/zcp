# 贡献 zcp

[English](CONTRIBUTING.md)

感谢你对 zcp 的关注。这是预发布复制软件：正确性、可测性和可复现性能优先于增加并发度。

## 开始前

1. 阅读 [README](README.zh-CN.md)、[设计文档](docs/design.zh-CN.md) 和现有 issue。
2. 对较大工作先开 issue，说明语义、测试和预期性能影响。
3. 让每个 pull request 保持聚焦且易于审查。

## 本地环境

- Zig `0.16.0`
- POSIX shell，用于集成测试和 benchmark 脚本
- Linux 或 macOS；目前 Linux 快速路径覆盖最完整

```sh
zig build test
zig build -Doptimize=ReleaseFast
sh tests/integration.sh
```

若全局 Zig 缓存不可写：

```sh
ZIG_GLOBAL_CACHE_DIR=/tmp/zcp-zig-cache zig build test
```

## 代码与测试要求

- 不得静默丢弃 I/O、建目录或线程错误。
- 修改复制语义时更新 CLI 帮助、README、设计文档和集成测试。
- 每个新增失败路径均需覆盖非零退出与目标状态。
- 路径按字节处理，不假定 UTF-8。
- 不提交生成 fixture、构建产物、私有路径、凭证或机器缓存。

## 性能改动

性能 PR 必须提供命令、OS/内核、CPU、内存、文件系统、缓存状态、Zig 版本、优化模式、数据集、重复次数、中位数/P95 与正确性验证。适用时应与 `cp` 和固定版本 `cpx` 比较等价语义；单次热缓存结果不能作为通用性能结论。

## Pull request

请使用 PR 模板，说明用户可见变化、已执行验证和性能影响。提交贡献即表示同意按 [MIT 许可证](LICENSE) 分发。
