# Release Checklist

[简体中文](release-checklist.zh-CN.md)

## Project and legal

- [ ] Confirm the [MIT License](../LICENSE) copyright holder/year is correct.
- [ ] Ensure all contributors and dependencies are compatible with MIT distribution.
- [ ] Configure repository description, topics, homepage, default branch, and maintainer contacts.
- [ ] Publish or update [MAINTAINERS.md](../MAINTAINERS.md).

## Version and documentation

- [ ] Update `build.zig.zon`, [CHANGELOG](../CHANGELOG.md), and release notes.
- [ ] Keep English and Chinese documentation in sync.
- [ ] Verify CLI help, README, design, and compatibility matrix agree.
- [ ] State unsupported `cp` semantics; do not overstate benchmark results.

## Quality and security

- [ ] `zig build test`
- [ ] `zig build -Doptimize=ReleaseFast`
- [ ] `sh tests/integration.sh`
- [ ] Exercise missing source, invalid destination, destination-inside-source, and type-conflict paths.
- [ ] Check for generated fixtures, build outputs, secrets, absolute private paths, and personal data.
- [ ] Enable GitHub Private Vulnerability Reporting and verify `SECURITY.md` contact instructions.

## Performance and artifacts

- [ ] Record build command, Zig version, binary SHA-256, and signing policy.
- [ ] Run the benchmark protocol in [comparison.md](comparison.md); retain raw data.
- [ ] Publish performance claims only with equivalent semantics and complete environment data.

## GitHub configuration

- [ ] Enable branch protection and required CI checks.
- [ ] Configure issue templates, pull-request template, labels, and Discussions.
- [ ] Configure release tags and notes.
