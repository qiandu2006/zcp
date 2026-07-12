# Compatibility and Benchmark Report

[简体中文](comparison.zh-CN.md) · [README](../README.md)

> This is engineering evidence, not a compatibility or performance guarantee. Results apply only to the recorded versions, commands, hardware, filesystem, and cache state.

## Compared tools

| Tool | Version / source | Command used for recursive directories |
| --- | --- | --- |
| GNU `cp` | coreutils 9.11 | `cp -R SOURCE DESTINATION` |
| zcp | Zig 0.16.0, ReleaseFast | `zcp SOURCE DESTINATION` |
| Rust `cpx` | crates.io 0.1.4, `11happy/cpx` | `cpx -r SOURCE DESTINATION` |

All recorded benchmark runs validate copied content with `diff -qr`. zcp does not preserve archive metadata, so these are regular-file-content comparisons, not `cp -a` comparisons.

## Compatibility snapshot

| Capability | GNU cp | zcp | cpx 0.1.4 |
| --- | --- | --- | --- |
| Regular files | Yes | Yes | Yes |
| Recursive directories | Yes | Yes | Yes |
| Dynamic file parallelism | No | Yes | Yes |
| Reflink/CoW option | Yes | Linux `auto/always/never` | Yes |
| Symlink policy | Yes | `-P/-H/-L`, with depth guard | Yes |
| Hard-link preservation | Yes | Repeated inode links within one source tree | Yes |
| Attributes / ACL / xattr | Yes | mode/timestamps, Linux ownership/xattr/ACL | Yes, Linux options |
| Sparse files | Yes | Linux `SEEK_DATA`/`SEEK_HOLE` | Implementation-dependent |
| Multiple sources | Yes | Yes | Yes |
| No-clobber / recursive aliases | Yes | `-n`, `-r/-R/-f` | Yes |
| Target directory / exclude | `-t`; no glob exclude | `-t`, `-e` glob | `-t`, `-e` glob |
| Update / attributes only | Yes | `-u`, `--attributes-only` | Attributes-only; no update flag |
| Remove destination / source link | Yes | Yes | Yes |
| Dry run | No | Yes | No |
| Cooperative signal cancellation | Mature signal behavior | SIGINT/SIGTERM flag and atomic-temp cleanup | Yes |
| Interactive / backup | Yes | `-i`, simple `-b` | Yes |
| Atomic replacement / resume | No generic atomic mode | Per-file `--atomic`; prefix-verified partial resume | Partial resume support |
| Configuration file | No | User/explicit key-value file plus `init/show/path` | TOML plus `init/show/path` |
| Special-file policy | Yes | Explicit rejection (no silent success) | Limited/platform-dependent |

zcp is intentionally not `cp -a` compatible today. See [design.md](design.md) for the compatibility roadmap.

## Recorded results

The test machine was an AMD Ryzen 7 PRO 4750U (8 cores / 16 threads), 38 GiB RAM, Linux `7.1.3-arch1-2`. Each tool ran five times in alternating order; tables report the median. Every recorded TSV row has status `0` and passed content verification.

### Final maturity regression (tmpfs, reflink disabled)

This post-implementation run used GNU cp 9.11, zcp ReleaseFast with `--no-config --reflink=never`, and cpx 0.1.4 with `-r`. Disabling zcp reflink makes the data-transfer comparison explicit.

| Scenario | cp median / P95 | zcp median / P95 | cpx median / P95 | Median winner |
| --- | ---: | ---: | ---: | --- |
| Small | 0.262064 / 0.295881 s | **0.115701 / 0.140413 s** | 2.633141 / 2.692570 s | zcp |
| Mixed | 0.226986 / 0.230684 s | **0.098375 / 0.103636 s** | 0.235469 / 0.242520 s | zcp |
| Large | 0.348266 / 0.357926 s | **0.341403 / 0.363975 s** | 0.392850 / 0.415415 s | zcp |

Raw data: [tmpfs v3 final TSV](../bench/results/linux-tmpfs-v3-final-2026-07-12.tsv). All 45 copies returned status `0` and passed `diff -qr`. zcp is 2.3× faster than cp and 22.8× faster than cpx on the small-file median, and 2.3×/2.4× faster on mixed. For one 512 MiB file, zcp leads cp by 2.0% and cpx by 15.1%; the cp margin does not meet the 10% publication threshold and does not establish a general single-file lead.

### tmpfs stress workload

| Scenario | Dataset | cp | zcp | cpx | Fastest |
| --- | ---: | ---: | ---: | ---: | --- |
| Small | 10,000 files, 40,960,000 B | 0.172616 s | **0.062009 s** | 2.624350 s | zcp |
| Mixed | 1,064 files, 272,531,456 B | 0.181394 s | **0.071733 s** | 0.202170 s | zcp |
| Large | 1 file, 536,870,912 B | 0.294018 s | 0.285496 s | **0.285120 s** | cpx |

Raw data: [tmpfs v2 TSV](../bench/results/linux-tmpfs-v2-stress-2026-07-12.tsv). zcp leads the small and mixed workloads, but the single-large-file difference is measurement noise and does not meet the project’s 10% publication threshold.

### Btrfs/NVMe stress workload

The same dataset was copied within a Btrfs workspace. zcp attempts FICLONE, then falls back when necessary.

| Scenario | cp | zcp | cpx | Fastest |
| --- | ---: | ---: | ---: | --- |
| Small | 0.492220 s | **0.305275 s** | 2.926598 s | zcp |
| Mixed | 0.082041 s | **0.066192 s** | 0.087207 s | zcp |
| Large | **0.053302 s** | 0.054286 s | 0.064897 s | cp |

Raw data: [Btrfs/NVMe v2 TSV](../bench/results/linux-btrfs-v2-stress-2026-07-12.tsv).

## Reproduce

```sh
sh bench/generate-fixtures.sh /tmp/zcp-fixtures
zig build -Doptimize=ReleaseFast

# cp and zcp
sh bench/run-local.sh /tmp/zcp-fixtures

# include a fixed cpx binary
CPX_BIN=/absolute/path/to/cpx CPX_ARGS='-r' ZCP_ARGS='--no-config' \
  sh bench/run-local.sh /tmp/zcp-fixtures
```

For stress fixtures:

```sh
SMALL_FILES=10000 MIXED_SMALL_FILES=1000 \
MIXED_LARGE_FILES=64 MIXED_LARGE_MIB=4 LARGE_MIB=512 \
  sh bench/generate-fixtures.sh /tmp/zcp-stress
```

Set `DEST_ROOT` to place benchmark destinations on a chosen filesystem. Record OS/kernel, CPU, memory, filesystem, cache state, tool versions, commands, dataset, median/P95, CPU/RSS, errors, and raw TSV. Do not compare results with different copy semantics.

## Interpretation

zcp covers the main cpx 0.1.4 copy-policy and configuration-management surface, including link-following modes, Linux metadata, target directories, excludes, update, dry-run, interactive overwrite, backup modes, parents, source hard links, cancellation, reflink controls, user/explicit configuration, and prefix-verified partial resume. Unsupported special files fail explicitly instead of disappearing from a successful copy. Persistent resume manifests and opt-in special-file creation remain gaps. zcp has no demonstrated general advantage for single large files.
