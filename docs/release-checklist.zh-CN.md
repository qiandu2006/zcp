# 发布前检查清单

[English](release-checklist.md)

## 项目与法律

- [ ] 确认 [MIT 许可证](../LICENSE) 的版权主体与年份正确。
- [ ] 确保所有贡献和依赖均可按 MIT 分发。
- [ ] 配置仓库描述、主题、主页、默认分支和维护者联系方式。
- [ ] 发布或更新 [MAINTAINERS.md](../MAINTAINERS.md)。

## 版本与文档

- [ ] 更新 `build.zig.zon`、[CHANGELOG](../CHANGELOG.zh-CN.md) 和 release notes。
- [ ] 保持英文与中文文档同步。
- [ ] 核对 CLI 帮助、README、设计与兼容性矩阵一致。
- [ ] 明确不支持的 `cp` 语义，避免夸大 benchmark 结果。

## 质量与安全

- [ ] `zig build test`
- [ ] `zig build -Doptimize=ReleaseFast`
- [ ] `sh tests/integration.sh`
- [ ] 覆盖源不存在、非法目标、目标位于源内和类型冲突路径。
- [ ] 检查生成 fixture、构建产物、凭证、私有绝对路径和个人数据。
- [ ] 启用 GitHub Private Vulnerability Reporting，并核对 `SECURITY.md` 联系说明。

## 性能与发布物

- [ ] 记录构建命令、Zig 版本、二进制 SHA-256 与签名策略。
- [ ] 按 [comparison.md](comparison.md) 协议运行 benchmark 并保留原始数据。
- [ ] 只在语义等价且环境信息完整时发布性能主张。

## GitHub 配置

- [ ] 启用分支保护和必需 CI 检查。
- [ ] 配置 issue 模板、PR 模板、标签和 Discussions。
- [ ] 配置 release tag 和说明。
