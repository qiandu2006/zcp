const std = @import("std");
const Io = std.Io;
const Dir = Io.Dir;
const types = @import("types.zig");
const copy = @import("copy.zig");

const REPORT_EVERY = 64;

pub fn run(
    io: Io,
    alloc: std.mem.Allocator,
    src_dir: Dir,
    dst_dir: Dir,
    entries: []const types.Entry,
    progress: *types.Progress,
    thread_count: u8,
    options: types.CopyOptions,
) !void {
    if (entries.len == 0) return;
    const worker_count: u8 = @intCast(@min(@as(usize, thread_count), entries.len));

    var next_index: std.atomic.Value(usize) = .init(0);
    var failures: std.atomic.Value(u64) = .init(0);

    const WorkerArg = struct {
        io: Io,
        src_dir: Dir,
        dst_dir: Dir,
        entries: []const types.Entry,
        next_index: *std.atomic.Value(usize),
        failures: *std.atomic.Value(u64),
        thread_idx: u8,
        progress: *types.Progress,
        options: types.CopyOptions,
    };

    if (worker_count == 1) {
        worker(WorkerArg{
            .io = io,
            .src_dir = src_dir,
            .dst_dir = dst_dir,
            .entries = entries,
            .next_index = &next_index,
            .failures = &failures,
            .thread_idx = 0,
            .progress = progress,
            .options = options,
        });
        if (options.canceled()) return error.Canceled;
        if (failures.load(.acquire) != 0) return error.CopyFailed;
        try createHardLinks(io, dst_dir, entries, progress, options);
        return;
    }

    const threads = try alloc.alloc(std.Thread, worker_count);
    defer alloc.free(threads);

    var idx: u8 = 0;
    for (threads) |*t| {
        const arg = WorkerArg{
            .io = io,
            .src_dir = src_dir,
            .dst_dir = dst_dir,
            .entries = entries,
            .next_index = &next_index,
            .failures = &failures,
            .thread_idx = idx,
            .progress = progress,
            .options = options,
        };

        t.* = std.Thread.spawn(.{}, worker, .{arg}) catch |err| {
            for (threads[0..idx]) |started| started.join();
            return err;
        };
        idx += 1;
    }

    for (threads) |t| t.join();
    if (options.canceled()) return error.Canceled;
    if (failures.load(.acquire) != 0) return error.CopyFailed;
    try createHardLinks(io, dst_dir, entries, progress, options);
}

fn worker(arg: anytype) void {
    var pending_count: u64 = 0;
    var pending_bytes: u64 = 0;

    while (true) {
        if (arg.options.canceled()) break;
        const index = arg.next_index.fetchAdd(1, .monotonic);
        if (index >= arg.entries.len) break;
        const entry = arg.entries[index];
        if (entry.kind != .file and entry.kind != .sym_link) continue;
        if (entry.hardlink_target != null) continue;

        const bytes = (if (entry.kind == .sym_link)
            copy.copySymlink(arg.io, arg.src_dir, entry.src, arg.dst_dir, entry.dst, arg.options)
        else
            copy.copyFile(arg.io, arg.src_dir, entry.src, arg.dst_dir, entry.dst, arg.options)) catch |err| {
            std.log.err("cannot copy '{s}' to '{s}': {}", .{ entry.src, entry.dst, err });
            _ = arg.failures.fetchAdd(1, .monotonic);
            arg.progress.addFailure(arg.io);
            continue;
        };
        pending_count += 1;
        pending_bytes += bytes;

        if (pending_count == REPORT_EVERY) {
            arg.progress.addSuccess(arg.io, arg.thread_idx, pending_count, pending_bytes);
            pending_count = 0;
            pending_bytes = 0;
        }
    }

    if (pending_count > 0) arg.progress.addSuccess(arg.io, arg.thread_idx, pending_count, pending_bytes);
}

fn createHardLinks(io: Io, dst_dir: Dir, entries: []const types.Entry, progress: *types.Progress, options: types.CopyOptions) !void {
    for (entries) |entry| {
        const target = entry.hardlink_target orelse continue;
        if (options.no_clobber) {
            if (dst_dir.statFile(io, entry.dst, .{ .follow_symlinks = false })) |_| {
                return error.PathAlreadyExists;
            } else |err| switch (err) {
                error.FileNotFound => {},
                else => return err,
            }
        } else {
            dst_dir.deleteFile(io, entry.dst) catch |err| switch (err) {
                error.FileNotFound => {},
                else => return err,
            };
        }
        try Dir.hardLink(dst_dir, target, dst_dir, entry.dst, io, .{});
        progress.addSuccess(io, 0, 1, 0);
    }
}
