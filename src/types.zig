const std = @import("std");

pub const ReflinkMode = enum { auto, always, never };
pub const BackupMode = enum { none, simple, numbered, existing };
pub const FollowMode = enum { never, command_line, all };

pub const CopyOptions = struct {
    preserve: bool = false,
    no_clobber: bool = false,
    atomic: bool = false,
    update: bool = false,
    attributes_only: bool = false,
    remove_destination: bool = false,
    hard_link: bool = false,
    dry_run: bool = false,
    exclude: []const []const u8 = &.{},
    abort: ?*const std.atomic.Value(bool) = null,
    resume_mode: bool = false,
    backup: BackupMode = .none,
    interactive: bool = false,
    preserve_xattrs: bool = false,
    preserve_ownership: bool = false,
    reflink: ReflinkMode = .auto,
    parents: bool = false,
    follow: FollowMode = .command_line,

    pub fn canceled(self: CopyOptions) bool {
        return if (self.abort) |flag| flag.load(.acquire) else false;
    }
};

pub const Entry = struct {
    src: [:0]const u8,
    dst: [:0]const u8,
    size: u64,
    kind: std.Io.File.Kind,
    permissions: std.Io.File.Permissions = .default_file,
    atime: ?std.Io.Timestamp = null,
    mtime: ?std.Io.Timestamp = null,
    hardlink_target: ?[:0]const u8 = null,
};

pub const Progress = struct {
    slots_files: []std.atomic.Value(u64),
    slots_bytes: []std.atomic.Value(u64),
    total_files: u64,
    failed_files: std.atomic.Value(u64) = .init(0),
    done: std.atomic.Value(bool) = .init(false),
    wake: std.Io.Semaphore = .{},

    pub fn init(alloc: std.mem.Allocator, total_files: u64, thread_count: u8) !Progress {
        const slots = try alloc.alloc(std.atomic.Value(u64), thread_count);
        errdefer alloc.free(slots);
        const byte_slots = try alloc.alloc(std.atomic.Value(u64), thread_count);
        @memset(slots, .init(0));
        @memset(byte_slots, .init(0));
        return .{ .slots_files = slots, .slots_bytes = byte_slots, .total_files = total_files };
    }

    pub fn deinit(self: *Progress, alloc: std.mem.Allocator) void {
        alloc.free(self.slots_files);
        alloc.free(self.slots_bytes);
    }

    pub fn addSuccess(self: *Progress, io: std.Io, thread_idx: u8, count: u64, bytes: u64) void {
        _ = self.slots_files[thread_idx].fetchAdd(count, .monotonic);
        _ = self.slots_bytes[thread_idx].fetchAdd(bytes, .monotonic);
        self.wake.post(io);
    }

    pub fn addFailure(self: *Progress, io: std.Io) void {
        _ = self.failed_files.fetchAdd(1, .monotonic);
        self.wake.post(io);
    }

    pub fn finish(self: *Progress, io: std.Io) void {
        self.done.store(true, .release);
        self.wake.post(io);
    }

    pub fn aggregate(self: *const Progress) u64 {
        var total: u64 = 0;
        for (self.slots_files) |*slot| {
            total += slot.load(.monotonic);
        }
        return total;
    }

    pub fn aggregateBytes(self: *const Progress) u64 {
        var total: u64 = 0;
        for (self.slots_bytes) |*slot| total += slot.load(.monotonic);
        return total;
    }
};
