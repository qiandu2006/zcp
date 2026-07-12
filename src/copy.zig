const std = @import("std");
const Io = std.Io;
const File = Io.File;
const Dir = Io.Dir;
const builtin = @import("builtin");

const types = @import("types.zig");
const Entry = types.Entry;

const is_darwin = builtin.os.tag.isDarwin();
const is_linux = builtin.os.tag == .linux;

pub fn copyFile(io: Io, src_dir: Dir, rel_path: []const u8, dst_dir: Dir, dst_path: []const u8, options: types.CopyOptions) !u64 {
    if (options.canceled()) return error.Canceled;
    const src_file = try Dir.openFile(src_dir, io, rel_path, .{ .mode = .read_only });
    defer src_file.close(io);

    const stat = try src_file.stat(io);
    if (dst_dir.openFile(io, dst_path, .{ .mode = .read_only, .allow_directory = false })) |existing| {
        defer existing.close(io);
        if (try sameFileIdentity(io, src_file, existing)) return error.SourceAndDestinationAreTheSame;
    } else |err| switch (err) {
        error.FileNotFound, error.IsDir => {},
        else => return err,
    }
    if (options.resume_mode and !options.atomic) {
        if (try destinationPrefixLength(io, src_file, stat.size, dst_dir, dst_path, options)) |resume_offset| {
            if (resume_offset == stat.size) return 0;
            const resume_file = try dst_dir.openFile(io, dst_path, .{ .mode = .read_write, .allow_directory = false });
            defer resume_file.close(io);
            try copyRangeGeneric(io, src_file, resume_file, resume_offset, stat.size - resume_offset, options);
            if (options.preserve) {
                if (options.preserve_ownership) {
                    if (!is_linux) return error.OwnershipUnsupported;
                    try copyOwnershipLinux(src_file, resume_file, io);
                }
                try resume_file.setPermissions(io, stat.permissions);
                try resume_file.setTimestamps(io, .{
                    .access_timestamp = .init(stat.atime),
                    .modify_timestamp = .init(stat.mtime),
                });
            }
            if (options.preserve_xattrs) try copyXattrsLinux(src_file, resume_file);
            return stat.size - resume_offset;
        }
    }
    if (options.update) {
        if (dst_dir.statFile(io, dst_path, .{ .follow_symlinks = true })) |dst_stat| {
            if (dst_stat.mtime.nanoseconds >= stat.mtime.nanoseconds) return 0;
        } else |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        }
    }
    if (options.no_clobber) {
        if (dst_dir.statFile(io, dst_path, .{ .follow_symlinks = false })) |_| {
            return error.PathAlreadyExists;
        } else |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        }
    }
    if (options.interactive) {
        if (dst_dir.statFile(io, dst_path, .{ .follow_symlinks = false })) |_| {
            if (!try confirmOverwrite(dst_path)) return error.UserDeclined;
        } else |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        }
    }
    if (options.backup != .none) try backupDestination(io, dst_dir, dst_path, options.backup);
    if (options.remove_destination or options.hard_link) {
        dst_dir.deleteFile(io, dst_path) catch |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        };
    }
    if (options.hard_link) {
        try Dir.hardLink(src_dir, rel_path, dst_dir, dst_path, io, .{});
        return 0;
    }
    var temp_buf: [4096]u8 = undefined;
    const write_path = if (options.atomic)
        try std.fmt.bufPrint(&temp_buf, "{s}.zcp-tmp", .{dst_path})
    else
        dst_path;
    var committed = false;
    defer if (!committed and (options.atomic or options.canceled())) dst_dir.deleteFile(io, write_path) catch {};
    const dst_file = try Dir.createFile(dst_dir, io, write_path, .{ .read = true, .truncate = !options.atomic, .exclusive = options.atomic });
    defer dst_file.close(io);

    const copied = if (options.attributes_only)
        0
    else if (is_darwin)
        try copyDarwin(src_file, dst_file, stat.size, options)
    else if (is_linux)
        try copyLinux(io, src_file, dst_file, stat.size, options)
    else
        try copyGeneric(io, src_file, dst_file, stat.size, options);
    if (options.preserve) {
        if (options.preserve_ownership) {
            if (!is_linux) return error.OwnershipUnsupported;
            try copyOwnershipLinux(src_file, dst_file, io);
        }
        try dst_file.setPermissions(io, stat.permissions);
        try dst_file.setTimestamps(io, .{
            .access_timestamp = .init(stat.atime),
            .modify_timestamp = .init(stat.mtime),
        });
    }
    if (options.preserve_xattrs) {
        if (!is_linux) return error.XattrsUnsupported;
        try copyXattrsLinux(src_file, dst_file);
    }
    if (options.canceled()) return error.Canceled;
    if (options.atomic) {
        try Dir.rename(dst_dir, write_path, dst_dir, dst_path, io);
        committed = true;
    }
    committed = true;
    return copied;
}

fn sameFileIdentity(io: std.Io, a: File, b: File) !bool {
    if (is_linux) {
        var a_stat: std.os.linux.Statx = undefined;
        var b_stat: std.os.linux.Statx = undefined;
        const mask = std.os.linux.STATX.BASIC_STATS;
        if (std.os.linux.errno(std.os.linux.statx(a.handle, "", std.os.linux.AT.EMPTY_PATH, mask, &a_stat)) != .SUCCESS) return error.FileIdentityFailed;
        if (std.os.linux.errno(std.os.linux.statx(b.handle, "", std.os.linux.AT.EMPTY_PATH, mask, &b_stat)) != .SUCCESS) return error.FileIdentityFailed;
        return a_stat.ino == b_stat.ino and
            a_stat.dev_major == b_stat.dev_major and
            a_stat.dev_minor == b_stat.dev_minor;
    }
    return (try a.stat(io)).inode == (try b.stat(io)).inode;
}

fn copyOwnershipLinux(src: File, dst: File, io: Io) !void {
    var statx_buf: std.os.linux.Statx = undefined;
    const rc = std.os.linux.statx(src.handle, "", std.os.linux.AT.EMPTY_PATH, std.os.linux.STATX.BASIC_STATS, &statx_buf);
    if (std.os.linux.errno(rc) != .SUCCESS) return error.OwnershipReadFailed;
    try dst.setOwner(io, statx_buf.uid, statx_buf.gid);
}

fn copyXattrsLinux(src: File, dst: File) !void {
    var names_buf: [64 * 1024]u8 = undefined;
    const names_rc = std.os.linux.flistxattr(src.handle, &names_buf, names_buf.len);
    switch (std.os.linux.errno(names_rc)) {
        .SUCCESS => {},
        .OPNOTSUPP => return error.XattrsUnsupported,
        .RANGE => return error.XattrListTooLarge,
        else => return error.XattrReadFailed,
    }
    const names_len: usize = @intCast(names_rc);
    var value_buf: [64 * 1024]u8 = undefined;
    var start: usize = 0;
    while (start < names_len) {
        const relative_end = std.mem.indexOfScalar(u8, names_buf[start..names_len], 0) orelse return error.InvalidXattrList;
        const end = start + relative_end;
        const name: [:0]const u8 = names_buf[start..end :0];
        const value_rc = std.os.linux.fgetxattr(src.handle, name.ptr, &value_buf, value_buf.len);
        switch (std.os.linux.errno(value_rc)) {
            .SUCCESS => {},
            .RANGE => return error.XattrValueTooLarge,
            else => return error.XattrReadFailed,
        }
        const value_len: usize = @intCast(value_rc);
        const set_rc = std.os.linux.fsetxattr(dst.handle, name.ptr, value_buf[0..value_len].ptr, value_len, 0);
        if (std.os.linux.errno(set_rc) != .SUCCESS) return error.XattrWriteFailed;
        start = end + 1;
    }
}

fn destinationPrefixLength(io: Io, src: File, size: u64, dst_dir: Dir, dst_path: []const u8, options: types.CopyOptions) !?u64 {
    const dst = dst_dir.openFile(io, dst_path, .{ .mode = .read_only }) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
    defer dst.close(io);
    const dst_stat = try dst.stat(io);
    if (dst_stat.size > size) return null;
    var src_buf: [256 * 1024]u8 = undefined;
    var dst_buf: [256 * 1024]u8 = undefined;
    var offset: u64 = 0;
    while (offset < dst_stat.size) {
        if (options.canceled()) return error.Canceled;
        const len: usize = @intCast(@min(src_buf.len, dst_stat.size - offset));
        const src_n = try src.readPositionalAll(io, src_buf[0..len], offset);
        const dst_n = try dst.readPositionalAll(io, dst_buf[0..len], offset);
        if (src_n != dst_n or !std.mem.eql(u8, src_buf[0..src_n], dst_buf[0..dst_n])) return null;
        if (src_n == 0) break;
        offset += src_n;
    }
    return if (offset == dst_stat.size) offset else null;
}

fn confirmOverwrite(dst_path: []const u8) !bool {
    std.debug.print("overwrite '{s}'? [y/N] ", .{dst_path});
    var answer: [8]u8 = undefined;
    const n = try std.posix.read(std.posix.STDIN_FILENO, &answer);
    return n > 0 and (answer[0] == 'y' or answer[0] == 'Y');
}

fn backupDestination(io: Io, dst_dir: Dir, dst_path: []const u8, requested_mode: types.BackupMode) !void {
    if (dst_dir.statFile(io, dst_path, .{ .follow_symlinks = false })) |_| {
        var backup_buf: [4096]u8 = undefined;
        var mode = requested_mode;
        if (mode == .existing) {
            var probe_buf: [4096]u8 = undefined;
            const probe = try std.fmt.bufPrint(&probe_buf, "{s}.~1~", .{dst_path});
            mode = if (pathExists(io, dst_dir, probe)) .numbered else .simple;
        }
        const backup_path = if (mode == .numbered) numbered: {
            var number: usize = 1;
            while (number < 100_000) : (number += 1) {
                const candidate = try std.fmt.bufPrint(&backup_buf, "{s}.~{}~", .{ dst_path, number });
                if (!pathExists(io, dst_dir, candidate)) break :numbered candidate;
            }
            return error.TooManyBackups;
        } else try std.fmt.bufPrint(&backup_buf, "{s}~", .{dst_path});
        dst_dir.deleteFile(io, backup_path) catch |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        };
        try Dir.rename(dst_dir, dst_path, dst_dir, backup_path, io);
    } else |err| switch (err) {
        error.FileNotFound => {},
        else => return err,
    }
}

fn pathExists(io: Io, dir: Dir, path: []const u8) bool {
    _ = dir.statFile(io, path, .{ .follow_symlinks = false }) catch return false;
    return true;
}

pub fn copySymlink(io: Io, src_dir: Dir, rel_path: []const u8, dst_dir: Dir, dst_path: []const u8, options: types.CopyOptions) !u64 {
    if (options.no_clobber) {
        if (dst_dir.statFile(io, dst_path, .{ .follow_symlinks = false })) |_| {
            return error.PathAlreadyExists;
        } else |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        }
    }
    var target_buf: [4096]u8 = undefined;
    const target_len = try src_dir.readLink(io, rel_path, &target_buf);
    if (options.atomic)
        try dst_dir.symLinkAtomic(io, target_buf[0..target_len], dst_path, .{})
    else
        try dst_dir.symLink(io, target_buf[0..target_len], dst_path, .{});
    return target_len;
}

fn copyDarwin(src: File, dst: File, size: u64, options: types.CopyOptions) !u64 {
    while (true) {
        if (options.canceled()) return error.Canceled;
        const rc = std.c.fcopyfile(src.handle, dst.handle, null, .{ .DATA = true });
        switch (std.c.errno(rc)) {
            .SUCCESS => return size,
            .INTR => {},
            else => return error.CopyFailed,
        }
    }
}

fn copyLinux(io: Io, src: File, dst: File, size: u64, options: types.CopyOptions) !u64 {
    // Linux FICLONE: transparently create a copy-on-write clone when the
    // source and destination filesystem supports it. Failure is expected on
    // tmpfs, cross-filesystem copies, and non-CoW filesystems.
    if (options.reflink != .never) {
        const ficlone: u32 = 0x40049409;
        const clone_rc = std.os.linux.ioctl(dst.handle, ficlone, @intCast(src.handle));
        if (std.os.linux.errno(clone_rc) == .SUCCESS) return size;
        if (options.reflink == .always) return error.ReflinkUnsupported;
    }

    if (try copySparseLinux(io, src, dst, size, options)) |copied| return copied;

    var remaining: i64 = @intCast(size);

    while (remaining > 0) {
        if (options.canceled()) return error.Canceled;
        const n = std.os.linux.copy_file_range(src.handle, null, dst.handle, null, @intCast(remaining), 0);
        switch (std.os.linux.errno(n)) {
            .SUCCESS => {
                if (n == 0) return copyGeneric(io, src, dst, size, options);
                remaining -= @intCast(n);
            },
            .INTR => {},
            else => {
                return copyGeneric(io, src, dst, size, options);
            },
        }
    }
    return size;
}

fn copySparseLinux(io: Io, src: File, dst: File, size: u64, options: types.CopyOptions) !?u64 {
    if (size == 0) return 0;
    const seek_data: usize = 3;
    const seek_hole: usize = 4;
    const first_hole_rc = std.os.linux.lseek(src.handle, 0, seek_hole);
    if (std.os.linux.errno(first_hole_rc) != .SUCCESS) return null;
    const first_hole: u64 = @intCast(first_hole_rc);
    if (first_hole >= size) return null;

    try dst.setLength(io, size);
    var cursor: u64 = 0;
    while (cursor < size) {
        if (options.canceled()) return error.Canceled;
        const data_rc = std.os.linux.lseek(src.handle, @intCast(cursor), seek_data);
        switch (std.os.linux.errno(data_rc)) {
            .SUCCESS => {},
            .NXIO => break,
            else => return null,
        }
        const data: u64 = @intCast(data_rc);
        if (data >= size) break;
        const hole_rc = std.os.linux.lseek(src.handle, @intCast(data), seek_hole);
        if (std.os.linux.errno(hole_rc) != .SUCCESS) return null;
        const hole = @min(size, @as(u64, @intCast(hole_rc)));
        try copyRangeGeneric(io, src, dst, data, hole - data, options);
        cursor = hole;
    }
    return size;
}

fn copyRangeGeneric(io: Io, src: File, dst: File, start: u64, length: u64, options: types.CopyOptions) !void {
    var buf: [256 * 1024]u8 = undefined;
    var remaining = length;
    var offset = start;
    while (remaining > 0) {
        if (options.canceled()) return error.Canceled;
        const to_read = @min(buf.len, remaining);
        const n = try src.readPositionalAll(io, buf[0..@intCast(to_read)], offset);
        if (n == 0) return error.UnexpectedEndOfFile;
        try dst.writePositionalAll(io, buf[0..n], offset);
        remaining -= n;
        offset += n;
    }
}

fn copyGeneric(io: Io, src: File, dst: File, size: u64, options: types.CopyOptions) !u64 {
    try copyRangeGeneric(io, src, dst, 0, size, options);
    return size;
}

pub fn walkEntries(io: Io, arena: std.mem.Allocator, src_path: []const u8, dst_dir: Dir, options: types.CopyOptions) !std.ArrayList(Entry) {
    const src_dir = (if (std.fs.path.isAbsolute(src_path))
        Dir.openDirAbsolute(io, src_path, .{ .iterate = true })
    else
        Dir.openDir(Dir.cwd(), io, src_path, .{ .iterate = true })) catch |err| {
        std.log.err("cannot open '{s}': {}", .{ src_path, err });
        return error.CannotOpenSource;
    };

    var walker = try Dir.walk(src_dir, arena);
    defer walker.deinit();

    var entries: std.ArrayList(Entry) = .empty;
    var hardlinks = std.AutoHashMap(File.INode, [:0]const u8).init(arena);
    defer hardlinks.deinit();

    while (try walker.next(io)) |e| {
        if (isExcluded(e.path, options.exclude)) {
            if (e.kind == .directory) walker.leave(io);
            continue;
        }
        if (e.kind == .directory) {
            try Dir.createDirPath(dst_dir, io, e.path);
            continue;
        }
        var effective_kind = e.kind;
        if (e.kind == .sym_link and options.follow == .all) {
            const followed = try e.dir.statFile(io, e.basename, .{ .follow_symlinks = true });
            if (followed.kind == .file) effective_kind = .file;
            if (followed.kind == .directory) {
                if (e.depth() > 64) return error.SymLinkDepthExceeded;
                try Dir.createDirPath(dst_dir, io, e.path);
                var directory_entry = e;
                directory_entry.kind = .directory;
                try walker.inner.enter(io, directory_entry);
                continue;
            }
        }
        if (effective_kind != .file and effective_kind != .sym_link) {
            std.log.err("unsupported source entry type '{s}': {s}", .{ e.path, @tagName(effective_kind) });
            return error.UnsupportedFileType;
        }

        const src_owned = try arena.dupeZ(u8, e.path);
        const stat = try e.dir.statFile(io, e.basename, .{ .follow_symlinks = effective_kind == .file });

        var hardlink_target: ?[:0]const u8 = null;
        if (effective_kind == .file and stat.nlink > 1) {
            if (hardlinks.get(stat.inode)) |first_path| {
                hardlink_target = first_path;
            } else {
                try hardlinks.put(stat.inode, src_owned);
            }
        }

        try entries.append(arena, .{
            .src = src_owned,
            .dst = src_owned,
            .size = 0,
            .kind = effective_kind,
            .permissions = stat.permissions,
            .atime = stat.atime,
            .mtime = stat.mtime,
            .hardlink_target = hardlink_target,
        });
    }

    return entries;
}

pub fn isExcluded(path: []const u8, patterns: []const []const u8) bool {
    for (patterns) |pattern| if (globMatch(pattern, path)) return true;
    return false;
}

fn globMatch(pattern: []const u8, value: []const u8) bool {
    var p: usize = 0;
    var v: usize = 0;
    var star: ?usize = null;
    var retry: usize = 0;
    while (v < value.len) {
        if (p < pattern.len and (pattern[p] == '?' or pattern[p] == value[v])) {
            p += 1;
            v += 1;
        } else if (p < pattern.len and pattern[p] == '*') {
            star = p;
            p += 1;
            retry = v;
        } else if (star) |s| {
            p = s + 1;
            retry += 1;
            v = retry;
        } else return false;
    }
    while (p < pattern.len and pattern[p] == '*') p += 1;
    return p == pattern.len;
}

test "glob exclusions support star and question mark" {
    try std.testing.expect(globMatch("*.tmp", "nested/cache.tmp"));
    try std.testing.expect(globMatch("build/?ut", "build/out"));
    try std.testing.expect(!globMatch("*.log", "notes.txt"));
}
