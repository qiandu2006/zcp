#!/bin/sh
set -eu

ZCP=${ZCP:-./zig-out/bin/zcp}
case "$ZCP" in
    /*) ;;
    *) ZCP=$(pwd)/$ZCP ;;
esac
ROOT=${TMPDIR:-/tmp}/zcp-integration-$$
trap 'rm -rf "$ROOT"' EXIT INT TERM

mkdir -p "$ROOT/source tree/deep/empty" "$ROOT/empty-source"
printf 'relative-path\n' > "$ROOT/source tree/root.txt"
chmod 0751 "$ROOT/source tree/root.txt"
touch -d '2020-01-02 03:04:05 UTC' "$ROOT/source tree/root.txt" 2>/dev/null || true
dd if=/dev/zero of="$ROOT/source tree/deep/blob" bs=4096 count=8 status=none

(
    cd "$ROOT"
    "$ZCP" "source tree" destination >/dev/null 2>&1
)
diff -qr "$ROOT/source tree" "$ROOT/destination/source tree" >/dev/null
test -d "$ROOT/destination/source tree/deep/empty"

"$ZCP" "$ROOT/empty-source" "$ROOT/empty-destination" >/dev/null 2>&1
test -d "$ROOT/empty-destination/empty-source"

"$ZCP" "$ROOT/source tree/root.txt" "$ROOT/single-copy.txt" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/single-copy.txt"

"$ZCP" --atomic "$ROOT/source tree/root.txt" "$ROOT/atomic-copy.txt" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/atomic-copy.txt"
test ! -e "$ROOT/atomic-copy.txt.zcp-tmp"

"$ZCP" -p "$ROOT/source tree/root.txt" "$ROOT/preserved.txt" >/dev/null 2>&1
test "$(stat -c '%a' "$ROOT/source tree/root.txt")" = "$(stat -c '%a' "$ROOT/preserved.txt")"
test "$(stat -c '%Y' "$ROOT/source tree/root.txt")" = "$(stat -c '%Y' "$ROOT/preserved.txt")"

printf 'do-not-overwrite\n' > "$ROOT/no-clobber.txt"
if "$ZCP" -n "$ROOT/source tree/root.txt" "$ROOT/no-clobber.txt" >/dev/null 2>&1; then
    echo "no-clobber unexpectedly succeeded" >&2
    exit 1
fi
grep -q 'do-not-overwrite' "$ROOT/no-clobber.txt"

truncate -s 16M "$ROOT/sparse-source"
printf 'sparse-tail\n' | dd of="$ROOT/sparse-source" bs=1 seek=16777000 conv=notrunc status=none
"$ZCP" "$ROOT/sparse-source" "$ROOT/sparse-copy" >/dev/null 2>&1
cmp "$ROOT/sparse-source" "$ROOT/sparse-copy"
test "$(stat -c '%b' "$ROOT/sparse-copy")" -le "$(stat -c '%b' "$ROOT/sparse-source")"

mkdir -p "$ROOT/multi-destination"
"$ZCP" "$ROOT/source tree/root.txt" "$ROOT/sparse-source" "$ROOT/multi-destination" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/multi-destination/root.txt"
cmp "$ROOT/sparse-source" "$ROOT/multi-destination/sparse-source"

mkdir -p "$ROOT/target-directory"
"$ZCP" -t "$ROOT/target-directory" "$ROOT/source tree/root.txt" "$ROOT/sparse-source" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/target-directory/root.txt"
cmp "$ROOT/sparse-source" "$ROOT/target-directory/sparse-source"

printf 'excluded\n' > "$ROOT/source tree/skip.tmp"
"$ZCP" -e '*.tmp' "$ROOT/source tree" "$ROOT/exclude-destination" >/dev/null 2>&1
test ! -e "$ROOT/exclude-destination/source tree/skip.tmp"

printf 'old-source\n' > "$ROOT/update-source"
printf 'new-destination\n' > "$ROOT/update-destination"
touch -d '2020-01-01 UTC' "$ROOT/update-source" 2>/dev/null || true
touch -d '2021-01-01 UTC' "$ROOT/update-destination" 2>/dev/null || true
"$ZCP" -u "$ROOT/update-source" "$ROOT/update-destination" >/dev/null 2>&1
grep -q 'new-destination' "$ROOT/update-destination"

"$ZCP" --attributes-only -p "$ROOT/source tree/root.txt" "$ROOT/attributes-only" >/dev/null 2>&1
test ! -s "$ROOT/attributes-only"
test "$(stat -c '%a' "$ROOT/source tree/root.txt")" = "$(stat -c '%a' "$ROOT/attributes-only")"

"$ZCP" -l "$ROOT/source tree/root.txt" "$ROOT/source-hardlink" >/dev/null 2>&1
test "$(stat -c '%i' "$ROOT/source tree/root.txt")" = "$(stat -c '%i' "$ROOT/source-hardlink")"

"$ZCP" --dry-run "$ROOT/source tree/root.txt" "$ROOT/dry-run-output" > /dev/null 2> "$ROOT/dry-run.log"
test ! -e "$ROOT/dry-run-output"
grep -q 'would copy' "$ROOT/dry-run.log"

mkdir -p "$ROOT/dry-run-tree/sub"
printf 'preview\n' > "$ROOT/dry-run-tree/sub/file"
"$ZCP" --dry-run "$ROOT/dry-run-tree" "$ROOT/dry-run-tree-output" >/dev/null 2> "$ROOT/dry-run-tree.log"
test ! -e "$ROOT/dry-run-tree-output"
grep -q 'sub/file' "$ROOT/dry-run-tree.log"

printf 'victim-content\n' > "$ROOT/victim"
ln -s "$ROOT/victim" "$ROOT/remove-destination-link"
"$ZCP" --remove-destination "$ROOT/source tree/root.txt" "$ROOT/remove-destination-link" >/dev/null 2>&1
test ! -L "$ROOT/remove-destination-link"
grep -q 'victim-content' "$ROOT/victim"
cmp "$ROOT/source tree/root.txt" "$ROOT/remove-destination-link"

cp "$ROOT/source tree/root.txt" "$ROOT/resume-copy"
chmod 0444 "$ROOT/resume-copy"
"$ZCP" --resume "$ROOT/source tree/root.txt" "$ROOT/resume-copy" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/resume-copy"
chmod 0644 "$ROOT/resume-copy"

head -c 1024 "$ROOT/sparse-source" > "$ROOT/partial-resume"
"$ZCP" --resume "$ROOT/sparse-source" "$ROOT/partial-resume" >/dev/null 2>&1
cmp "$ROOT/sparse-source" "$ROOT/partial-resume"

printf 'old-backup\n' > "$ROOT/backup-destination"
"$ZCP" -b "$ROOT/source tree/root.txt" "$ROOT/backup-destination" >/dev/null 2>&1
grep -q 'old-backup' "$ROOT/backup-destination~"
cmp "$ROOT/source tree/root.txt" "$ROOT/backup-destination"

printf 'numbered-v1\n' > "$ROOT/numbered-destination"
"$ZCP" --backup=numbered "$ROOT/source tree/root.txt" "$ROOT/numbered-destination" >/dev/null 2>&1
test -f "$ROOT/numbered-destination.~1~"
printf 'numbered-v2\n' > "$ROOT/numbered-destination"
"$ZCP" --backup=existing "$ROOT/source tree/root.txt" "$ROOT/numbered-destination" >/dev/null 2>&1
test -f "$ROOT/numbered-destination.~2~"

mkdir -p "$ROOT/parents-destination"
(
    cd "$ROOT"
    "$ZCP" --parents -t parents-destination "source tree/root.txt" >/dev/null 2>&1
)
cmp "$ROOT/source tree/root.txt" "$ROOT/parents-destination/source tree/root.txt"

printf 'interactive-old\n' > "$ROOT/interactive-destination"
if printf 'n\n' | "$ZCP" -i "$ROOT/source tree/root.txt" "$ROOT/interactive-destination" >/dev/null 2>&1; then
    echo "interactive rejection unexpectedly succeeded" >&2
    exit 1
fi
grep -q 'interactive-old' "$ROOT/interactive-destination"
printf 'y\n' | "$ZCP" -i "$ROOT/source tree/root.txt" "$ROOT/interactive-destination" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/interactive-destination"

"$ZCP" --reflink=never "$ROOT/source tree/root.txt" "$ROOT/no-reflink-copy" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/no-reflink-copy"

if command -v setfattr >/dev/null 2>&1 && command -v getfattr >/dev/null 2>&1; then
    setfattr -n user.zcp-test -v xattr-value "$ROOT/source tree/root.txt"
    "$ZCP" --preserve=xattr "$ROOT/source tree/root.txt" "$ROOT/xattr-copy" >/dev/null 2>&1
    test "$(getfattr --only-values -n user.zcp-test "$ROOT/xattr-copy" 2>/dev/null)" = "xattr-value"
fi

"$ZCP" --preserve=ownership "$ROOT/source tree/root.txt" "$ROOT/ownership-copy" >/dev/null 2>&1
test "$(stat -c '%u:%g' "$ROOT/source tree/root.txt")" = "$(stat -c '%u:%g' "$ROOT/ownership-copy")"

if command -v setfacl >/dev/null 2>&1 && command -v getfacl >/dev/null 2>&1; then
    if setfacl -m u:nobody:r "$ROOT/source tree/root.txt" 2>/dev/null; then
        "$ZCP" --preserve=all "$ROOT/source tree/root.txt" "$ROOT/acl-copy" >/dev/null 2>&1
        test "$(getfacl -c "$ROOT/source tree/root.txt" 2>/dev/null)" = "$(getfacl -c "$ROOT/acl-copy" 2>/dev/null)"
    fi
fi

printf 'dry_run=true\njobs=2\nreflink="never"\n' > "$ROOT/zcp.conf"
"$ZCP" --config "$ROOT/zcp.conf" "$ROOT/source tree/root.txt" "$ROOT/config-dry-run" >/dev/null 2>&1
test ! -e "$ROOT/config-dry-run"
"$ZCP" --no-config --config "$ROOT/zcp.conf" "$ROOT/source tree/root.txt" "$ROOT/config-ignored" >/dev/null 2>&1
cmp "$ROOT/source tree/root.txt" "$ROOT/config-ignored"

HOME="$ROOT/config-home" "$ZCP" config path > "$ROOT/config-path"
grep -q '/.config/zcp/config$' "$ROOT/config-path"
HOME="$ROOT/config-home" "$ZCP" config init >/dev/null
test -f "$ROOT/config-home/.config/zcp/config"
HOME="$ROOT/config-home" "$ZCP" config show > "$ROOT/config-show"
grep -q '^reflink=auto$' "$ROOT/config-show"
if HOME="$ROOT/config-home" "$ZCP" config init >/dev/null 2>&1; then
    echo "config init unexpectedly replaced an existing file" >&2
    exit 1
fi
printf 'dry_run=true\n' > "$ROOT/config-home/.config/zcp/config"
HOME="$ROOT/config-home" "$ZCP" "$ROOT/source tree/root.txt" "$ROOT/auto-config-dry-run" >/dev/null 2>&1
test ! -e "$ROOT/auto-config-dry-run"
HOME="$ROOT/config-home" "$ZCP" config init --force >/dev/null

if command -v mkfifo >/dev/null 2>&1; then
    mkdir -p "$ROOT/special-source"
    mkfifo "$ROOT/special-source/pipe"
    if "$ZCP" "$ROOT/special-source" "$ROOT/special-destination" >/dev/null 2>&1; then
        echo "unsupported FIFO was silently accepted" >&2
        exit 1
    fi
fi

if "$ZCP" "$ROOT/source tree/root.txt" "$ROOT/source tree/root.txt" >/dev/null 2>&1; then
    echo "copying a file onto itself unexpectedly succeeded" >&2
    exit 1
fi

ln "$ROOT/source tree/root.txt" "$ROOT/same-inode-alias"
if "$ZCP" "$ROOT/source tree/root.txt" "$ROOT/same-inode-alias" >/dev/null 2>&1; then
    echo "copying onto a hard-link alias unexpectedly succeeded" >&2
    exit 1
fi
grep -q 'relative-path' "$ROOT/source tree/root.txt"

if "$ZCP" "$ROOT/source tree" "$ROOT/source tree" >/dev/null 2>&1; then
    echo "destination inside source unexpectedly succeeded" >&2
    exit 1
fi

if "$ZCP" "$ROOT/does-not-exist" "$ROOT/missing-output" >/dev/null 2>&1; then
    echo "missing source unexpectedly succeeded" >&2
    exit 1
fi

printf 'not a directory\n' > "$ROOT/not-dir"
if "$ZCP" "$ROOT/source tree" "$ROOT/not-dir/child" >/dev/null 2>&1; then
    echo "invalid destination unexpectedly succeeded" >&2
    exit 1
fi

mkdir -p "$ROOT/conflict/source tree"
mkdir -p "$ROOT/conflict/source tree/root.txt"
if "$ZCP" "$ROOT/source tree" "$ROOT/conflict" >/dev/null 2>&1; then
    echo "per-file destination conflict unexpectedly succeeded" >&2
    exit 1
fi

if ln -s "root.txt" "$ROOT/source tree/root-link" 2>/dev/null; then
    "$ZCP" "$ROOT/source tree" "$ROOT/link-destination" >/dev/null 2>&1
    test -L "$ROOT/link-destination/source tree/root-link"
    test "$(readlink "$ROOT/link-destination/source tree/root-link")" = "root.txt"

    "$ZCP" -L "$ROOT/source tree" "$ROOT/dereference-destination" >/dev/null 2>&1
    test ! -L "$ROOT/dereference-destination/source tree/root-link"
    cmp "$ROOT/source tree/root.txt" "$ROOT/dereference-destination/source tree/root-link"

    ln -s "$ROOT/source tree/root.txt" "$ROOT/command-link"
    "$ZCP" -P "$ROOT/command-link" "$ROOT/command-link-copy" >/dev/null 2>&1
    test -L "$ROOT/command-link-copy"
    "$ZCP" -H "$ROOT/command-link" "$ROOT/command-link-followed" >/dev/null 2>&1
    test ! -L "$ROOT/command-link-followed"
    cmp "$ROOT/source tree/root.txt" "$ROOT/command-link-followed"

    mkdir -p "$ROOT/link-target-dir"
    printf 'linked-directory\n' > "$ROOT/link-target-dir/file"
    ln -s "$ROOT/link-target-dir" "$ROOT/source tree/directory-link"
    "$ZCP" -L "$ROOT/source tree" "$ROOT/directory-link-destination" >/dev/null 2>&1
    test ! -L "$ROOT/directory-link-destination/source tree/directory-link"
    grep -q 'linked-directory' "$ROOT/directory-link-destination/source tree/directory-link/file"
fi

if ln "$ROOT/source tree/root.txt" "$ROOT/source tree/root-hardlink" 2>/dev/null; then
    "$ZCP" "$ROOT/source tree" "$ROOT/hardlink-destination" >/dev/null 2>&1
    test "$(stat -c '%i' "$ROOT/hardlink-destination/source tree/root.txt")" = "$(stat -c '%i' "$ROOT/hardlink-destination/source tree/root-hardlink")"
fi

printf 'integration tests passed\n'
