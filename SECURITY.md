# Security Policy

[简体中文](SECURITY.zh-CN.md)

## Supported versions

zcp is pre-release software and has no stable-version support commitment. Do not use it for the only copy of data, irreplaceable data, or workflows requiring `cp -a` fidelity.

## Reporting a vulnerability

Do not disclose issues that could cause data corruption, path escape, privilege bypass, denial of service, or code execution in a public issue.

Use GitHub Private Vulnerability Reporting when it is enabled for this repository. Until it is enabled, contact the repository owner privately through the contact information shown on the GitHub profile; do not include exploit details in public discussions.

Include the affected commit/version, OS, filesystem, Zig version, minimal reproduction, expected and actual behavior, impact, and possible mitigations.

## Current security boundaries

zcp provides optional per-regular-file `--atomic` commit, cooperative SIGINT/SIGTERM cancellation, cleanup of uncommitted atomic temporary files, repeated-inode hard-link reconstruction, Linux device/inode alias detection, and opt-in Linux ownership/xattr/ACL preservation. Unsupported special entries fail explicitly. It does not provide a whole-tree transaction, persistent partial-resume state, cross-platform device-aware alias detection, or special-file creation. Non-atomic files may already have been replaced when cancellation arrives. Keep source and destination under trusted paths and validate important output.
