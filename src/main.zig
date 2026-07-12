const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const copy = @import("copy.zig");
const pool = @import("pool.zig");
const progress_mod = @import("progress.zig");

var abort_requested: std.atomic.Value(bool) = .init(false);

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const gpa: std.mem.Allocator = init.gpa;

    const args = try init.minimal.args.toSlice(arena);
    if (try handleConfigCommand(io, arena, init.environ_map.*, args)) return;
    var jobs_override: ?u8 = null;
    var copy_options: types.CopyOptions = .{};
    var configured_path: ?[]const u8 = null;
    var disable_config = false;
    var scan_i: usize = 1;
    while (scan_i < args.len) : (scan_i += 1) {
        if (std.mem.eql(u8, args[scan_i], "--no-config")) {
            disable_config = true;
        } else if (std.mem.eql(u8, args[scan_i], "--config")) {
            scan_i += 1;
            if (scan_i >= args.len) return printUsage(io);
            configured_path = args[scan_i];
        }
    }
    if (!disable_config) {
        if (configured_path) |path| {
            try loadConfig(io, arena, path, &copy_options, &jobs_override);
        } else {
            const path = try defaultConfigPath(arena, init.environ_map.*);
            if (Io.Dir.cwd().access(io, path, .{})) {
                try loadConfig(io, arena, path, &copy_options, &jobs_override);
            } else |err| switch (err) {
                error.FileNotFound => {},
                else => return err,
            }
        }
    }
    abort_requested.store(false, .release);
    installSignalHandlers();
    copy_options.abort = &abort_requested;
    var positional: std.ArrayList([]const u8) = .empty;
    defer positional.deinit(arena);
    var excludes: std.ArrayList([]const u8) = .empty;
    defer excludes.deinit(arena);
    var target_directory: ?[]const u8 = null;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "-j")) {
            i += 1;
            if (i >= args.len) return printUsage(io);
            jobs_override = std.fmt.parseInt(u8, args[i], 10) catch return printUsage(io);
            if (jobs_override.? == 0) return printUsage(io);
        } else if (std.mem.eql(u8, args[i], "-p")) {
            copy_options.preserve = true;
        } else if (std.mem.eql(u8, args[i], "--preserve=xattr") or std.mem.eql(u8, args[i], "--preserve=all")) {
            copy_options.preserve = true;
            copy_options.preserve_xattrs = true;
            if (std.mem.eql(u8, args[i], "--preserve=all")) copy_options.preserve_ownership = true;
        } else if (std.mem.eql(u8, args[i], "--preserve=ownership")) {
            copy_options.preserve = true;
            copy_options.preserve_ownership = true;
        } else if (std.mem.eql(u8, args[i], "--config")) {
            i += 1;
            if (i >= args.len) return printUsage(io);
        } else if (std.mem.eql(u8, args[i], "--no-config")) {} else if (std.mem.eql(u8, args[i], "--reflink") or std.mem.eql(u8, args[i], "--reflink=auto")) {
            copy_options.reflink = .auto;
        } else if (std.mem.eql(u8, args[i], "--reflink=always")) {
            copy_options.reflink = .always;
        } else if (std.mem.eql(u8, args[i], "--reflink=never")) {
            copy_options.reflink = .never;
        } else if (std.mem.eql(u8, args[i], "-t") or std.mem.eql(u8, args[i], "--target-directory")) {
            i += 1;
            if (i >= args.len) return printUsage(io);
            target_directory = args[i];
        } else if (std.mem.eql(u8, args[i], "-e") or std.mem.eql(u8, args[i], "--exclude")) {
            i += 1;
            if (i >= args.len) return printUsage(io);
            try excludes.append(arena, args[i]);
        } else if (std.mem.eql(u8, args[i], "-n")) {
            copy_options.no_clobber = true;
        } else if (std.mem.eql(u8, args[i], "-u") or std.mem.eql(u8, args[i], "--update")) {
            copy_options.update = true;
        } else if (std.mem.eql(u8, args[i], "--atomic")) {
            copy_options.atomic = true;
        } else if (std.mem.eql(u8, args[i], "--attributes-only")) {
            copy_options.attributes_only = true;
            copy_options.preserve = true;
        } else if (std.mem.eql(u8, args[i], "--remove-destination")) {
            copy_options.remove_destination = true;
        } else if (std.mem.eql(u8, args[i], "-l") or std.mem.eql(u8, args[i], "--link")) {
            copy_options.hard_link = true;
        } else if (std.mem.eql(u8, args[i], "--dry-run")) {
            copy_options.dry_run = true;
        } else if (std.mem.eql(u8, args[i], "--resume")) {
            copy_options.resume_mode = true;
        } else if (std.mem.eql(u8, args[i], "-b") or std.mem.eql(u8, args[i], "--backup")) {
            copy_options.backup = .existing;
        } else if (std.mem.eql(u8, args[i], "--backup=none")) {
            copy_options.backup = .none;
        } else if (std.mem.eql(u8, args[i], "--backup=simple")) {
            copy_options.backup = .simple;
        } else if (std.mem.eql(u8, args[i], "--backup=numbered")) {
            copy_options.backup = .numbered;
        } else if (std.mem.eql(u8, args[i], "--backup=existing")) {
            copy_options.backup = .existing;
        } else if (std.mem.eql(u8, args[i], "--parents")) {
            copy_options.parents = true;
        } else if (std.mem.eql(u8, args[i], "-P") or std.mem.eql(u8, args[i], "--no-dereference")) {
            copy_options.follow = .never;
        } else if (std.mem.eql(u8, args[i], "-H") or std.mem.eql(u8, args[i], "--dereference-command-line")) {
            copy_options.follow = .command_line;
        } else if (std.mem.eql(u8, args[i], "-L") or std.mem.eql(u8, args[i], "--dereference")) {
            copy_options.follow = .all;
        } else if (std.mem.eql(u8, args[i], "-i") or std.mem.eql(u8, args[i], "--interactive")) {
            copy_options.interactive = true;
        } else if (std.mem.eql(u8, args[i], "-f") or std.mem.eql(u8, args[i], "-r") or std.mem.eql(u8, args[i], "-R")) {
            // -f is the default overwrite behavior; -r/-R are accepted for cp familiarity.
        } else if (std.mem.eql(u8, args[i], "--help")) {
            return printUsage(io);
        } else {
            try positional.append(arena, args[i]);
        }
    }
    copy_options.exclude = excludes.items;
    if (target_directory) |dst| {
        if (positional.items.len < 1) return printUsage(io);
        if (!copy_options.dry_run) try Io.Dir.createDirPath(Io.Dir.cwd(), io, dst);
        for (positional.items) |src| try copyOne(io, arena, gpa, src, dst, jobs_override, copy_options, true);
        return;
    }
    if (positional.items.len < 2) return printUsage(io);
    const dst = positional.items[positional.items.len - 1];
    const sources = positional.items[0 .. positional.items.len - 1];
    const multiple_sources = sources.len > 1;
    if (multiple_sources and !copy_options.dry_run) try Io.Dir.createDirPath(Io.Dir.cwd(), io, dst);
    for (sources) |src| try copyOne(io, arena, gpa, src, dst, jobs_override, copy_options, multiple_sources);
}

fn copyOne(io: Io, arena: std.mem.Allocator, gpa: std.mem.Allocator, src: []const u8, dst: []const u8, jobs_override: ?u8, copy_options: types.CopyOptions, multiple_sources: bool) !void {
    const source_lstat = try Io.Dir.cwd().statFile(io, src, .{ .follow_symlinks = false });
    if (source_lstat.kind == .sym_link and copy_options.follow == .never) {
        const actual_dst = if (multiple_sources)
            try destinationForSource(arena, dst, src, copy_options.parents)
        else
            dst;
        if (std.fs.path.dirname(actual_dst)) |parent| if (multiple_sources and copy_options.parents) try Io.Dir.createDirPath(Io.Dir.cwd(), io, parent);
        const src_parent = if (std.fs.path.dirname(src)) |parent|
            if (std.fs.path.isAbsolute(parent)) try Io.Dir.openDirAbsolute(io, parent, .{}) else try Io.Dir.openDir(Io.Dir.cwd(), io, parent, .{})
        else
            Io.Dir.cwd();
        _ = try copy.copySymlink(io, src_parent, std.fs.path.basename(src), Io.Dir.cwd(), actual_dst, copy_options);
        return;
    }
    var src_is_dir = false;
    {
        const f = (if (std.fs.path.isAbsolute(src))
            Io.Dir.openFileAbsolute(io, src, .{ .mode = .read_only, .allow_directory = true })
        else
            Io.Dir.openFile(Io.Dir.cwd(), io, src, .{ .mode = .read_only, .allow_directory = true })) catch {
            std.log.err("cannot access '{s}'", .{src});
            return error.CannotAccessSource;
        };
        const stat = try f.stat(io);
        f.close(io);
        src_is_dir = stat.kind == .directory;
    }

    if (copy_options.dry_run) return printDryRun(io, arena, src, dst, src_is_dir, copy_options);

    if (!src_is_dir) {
        const actual_dst = if (multiple_sources) blk: {
            break :blk try destinationForSource(arena, dst, src, copy_options.parents);
        } else dst;
        if (multiple_sources and copy_options.parents) {
            if (std.fs.path.dirname(actual_dst)) |parent| try Io.Dir.createDirPath(Io.Dir.cwd(), io, parent);
        }
        const src_abs = try std.fs.path.resolve(arena, &.{src});
        const dst_abs = try std.fs.path.resolve(arena, &.{actual_dst});
        if (std.mem.eql(u8, src_abs, dst_abs)) return error.SourceAndDestinationAreTheSame;
        const src_parent_dir = if (std.fs.path.dirname(src)) |d|
            if (std.fs.path.isAbsolute(d))
                try Io.Dir.openDirAbsolute(io, d, .{})
            else
                try Io.Dir.openDir(Io.Dir.cwd(), io, d, .{})
        else
            Io.Dir.cwd();
        const src_name = std.fs.path.basename(src);
        _ = try copy.copyFile(io, src_parent_dir, src_name, Io.Dir.cwd(), actual_dst, copy_options);
        const se = Io.File.stderr();
        var sb: [256]u8 = undefined;
        var sw: Io.File.Writer = .init(se, io, &sb);
        try sw.interface.print("Done.\n", .{});
        try sw.interface.flush();
        return;
    }

    const dst_dirpath = try destinationForSource(arena, dst, src, copy_options.parents);
    const src_abs = try std.fs.path.resolve(arena, &.{src});
    const dst_root_abs = try std.fs.path.resolve(arena, &.{dst_dirpath});
    if (pathIsWithin(dst_root_abs, src_abs)) return error.DestinationInsideSource;
    try Io.Dir.createDirPath(Io.Dir.cwd(), io, dst_dirpath);

    const dst_root_dir = if (std.fs.path.isAbsolute(dst_dirpath))
        try Io.Dir.openDirAbsolute(io, dst_dirpath, .{})
    else
        try Io.Dir.openDir(Io.Dir.cwd(), io, dst_dirpath, .{});
    defer dst_root_dir.close(io);

    var entries = try copy.walkEntries(io, arena, src, dst_root_dir, copy_options);
    defer entries.deinit(arena);

    var total_files: u64 = 0;
    for (entries.items) |e| {
        if (e.kind == .file or e.kind == .sym_link) total_files += 1;
    }

    const cpu_count = std.Thread.getCpuCount() catch 4;
    const auto_threads: u8 = @intCast(@min(cpu_count * 2, @as(usize, 32)));
    const thread_count = if (copy_options.interactive) 1 else jobs_override orelse auto_threads;

    var progress = try types.Progress.init(arena, total_files, thread_count);
    defer progress.deinit(arena);

    const show_progress = Io.File.stderr().isTty(io) catch false;
    const progress_thread: ?std.Thread = if (show_progress)
        try std.Thread.spawn(.{}, runProgress, .{ io, &progress })
    else
        null;
    defer {
        progress.finish(io);
        if (progress_thread) |t| t.join();
    }

    const src_walk_dir = if (std.fs.path.isAbsolute(src))
        try Io.Dir.openDirAbsolute(io, src, .{})
    else
        try Io.Dir.openDir(Io.Dir.cwd(), io, src, .{});
    defer src_walk_dir.close(io);

    try pool.run(io, gpa, src_walk_dir, dst_root_dir, entries.items, &progress, thread_count, copy_options);

    const se = Io.File.stderr();
    var sb: [256]u8 = undefined;
    var sw: Io.File.Writer = .init(se, io, &sb);
    try sw.interface.print("Done: {} files, {d:.1} MiB\n", .{ total_files, @as(f64, @floatFromInt(progress.aggregateBytes())) / (1024.0 * 1024.0) });
    try sw.interface.flush();
}

fn printDryRun(io: Io, arena: std.mem.Allocator, src: []const u8, dst: []const u8, src_is_dir: bool, options: types.CopyOptions) !void {
    const se = Io.File.stderr();
    var sb: [1024]u8 = undefined;
    var sw: Io.File.Writer = .init(se, io, &sb);
    if (!src_is_dir) {
        try sw.interface.print("would copy {s} -> {s}\n", .{ src, dst });
        try sw.interface.flush();
        return;
    }
    const dir = if (std.fs.path.isAbsolute(src))
        try Io.Dir.openDirAbsolute(io, src, .{ .iterate = true })
    else
        try Io.Dir.openDir(Io.Dir.cwd(), io, src, .{ .iterate = true });
    defer dir.close(io);
    var walker = try Io.Dir.walk(dir, arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (copy.isExcluded(entry.path, options.exclude)) {
            if (entry.kind == .directory) walker.leave(io);
            continue;
        }
        try sw.interface.print("would copy {s}/{s} -> {s}\n", .{ src, entry.path, dst });
    }
    try sw.interface.flush();
}

fn runProgress(io: Io, progress: *types.Progress) void {
    progress_mod.render(io, progress) catch {};
}

fn installSignalHandlers() void {
    const action: std.posix.Sigaction = .{
        .handler = .{ .handler = handleSignal },
        .mask = std.posix.sigemptyset(),
        .flags = 0,
    };
    std.posix.sigaction(.INT, &action, null);
    std.posix.sigaction(.TERM, &action, null);
}

fn handleSignal(_: std.posix.SIG) callconv(.c) void {
    abort_requested.store(true, .release);
}

fn loadConfig(io: Io, arena: std.mem.Allocator, path: []const u8, options: *types.CopyOptions, jobs: *?u8) !void {
    const contents = try Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(64 * 1024));
    var lines = std.mem.splitScalar(u8, contents, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const equal = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidConfig;
        const key = std.mem.trim(u8, line[0..equal], " \t");
        const value = std.mem.trim(u8, line[equal + 1 ..], " \t\"");
        if (std.mem.eql(u8, key, "jobs")) {
            jobs.* = try std.fmt.parseInt(u8, value, 10);
            if (jobs.*.? == 0) return error.InvalidConfig;
        } else if (std.mem.eql(u8, key, "preserve")) {
            options.preserve = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "xattrs")) {
            options.preserve_xattrs = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "atomic")) {
            options.atomic = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "no_clobber")) {
            options.no_clobber = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "update")) {
            options.update = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "resume")) {
            options.resume_mode = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "dry_run")) {
            options.dry_run = try parseConfigBool(value);
        } else if (std.mem.eql(u8, key, "reflink")) {
            options.reflink = if (std.mem.eql(u8, value, "always")) .always else if (std.mem.eql(u8, value, "never")) .never else if (std.mem.eql(u8, value, "auto")) .auto else return error.InvalidConfig;
        } else return error.InvalidConfig;
    }
}

fn parseConfigBool(value: []const u8) !bool {
    if (std.mem.eql(u8, value, "true")) return true;
    if (std.mem.eql(u8, value, "false")) return false;
    return error.InvalidConfig;
}

const default_config =
    \\# zcp configuration
    \\jobs=4
    \\preserve=false
    \\xattrs=false
    \\atomic=false
    \\no_clobber=false
    \\update=false
    \\resume=false
    \\dry_run=false
    \\reflink=auto
    \\
;

fn defaultConfigPath(arena: std.mem.Allocator, environ: std.process.Environ.Map) ![]const u8 {
    if (environ.get("XDG_CONFIG_HOME")) |base| return std.fmt.allocPrint(arena, "{s}/zcp/config", .{base});
    if (environ.get("HOME")) |home| return std.fmt.allocPrint(arena, "{s}/.config/zcp/config", .{home});
    return ".zcp.conf";
}

fn handleConfigCommand(io: Io, arena: std.mem.Allocator, environ: std.process.Environ.Map, args: []const []const u8) !bool {
    if (args.len < 2 or !std.mem.eql(u8, args[1], "config")) return false;
    if (args.len < 3) return printConfigUsage(io);

    var path: ?[]const u8 = null;
    var force = false;
    var i: usize = 3;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--config")) {
            i += 1;
            if (i >= args.len) return printConfigUsage(io);
            path = args[i];
        } else if (std.mem.eql(u8, args[i], "--force")) {
            force = true;
        } else return printConfigUsage(io);
    }
    const config_path = path orelse try defaultConfigPath(arena, environ);
    const command = args[2];

    if (std.mem.eql(u8, command, "path")) {
        try printStdout(io, "{s}\n", .{config_path});
        return true;
    }
    if (std.mem.eql(u8, command, "show")) {
        const contents = Io.Dir.cwd().readFileAlloc(io, config_path, arena, .limited(64 * 1024)) catch |err| switch (err) {
            error.FileNotFound => default_config,
            else => return err,
        };
        try printStdout(io, "{s}", .{contents});
        return true;
    }
    if (std.mem.eql(u8, command, "init")) {
        if (!force) {
            if (Io.Dir.cwd().access(io, config_path, .{})) {
                return error.ConfigAlreadyExists;
            } else |err| switch (err) {
                error.FileNotFound => {},
                else => return err,
            }
        }
        if (std.fs.path.dirname(config_path)) |parent| try Io.Dir.createDirPath(Io.Dir.cwd(), io, parent);
        try Io.Dir.writeFile(Io.Dir.cwd(), io, .{ .sub_path = config_path, .data = default_config });
        try printStdout(io, "Initialized {s}\n", .{config_path});
        return true;
    }
    return printConfigUsage(io);
}

fn printStdout(io: Io, comptime format: []const u8, args: anytype) !void {
    const out = Io.File.stdout();
    var buffer: [4096]u8 = undefined;
    var writer: Io.File.Writer = .init(out, io, &buffer);
    try writer.interface.print(format, args);
    try writer.interface.flush();
}

fn printConfigUsage(io: Io) !bool {
    try printStdout(io, "Usage: zcp config <init|show|path> [--config PATH] [--force]\n", .{});
    return true;
}

fn pathIsWithin(child: []const u8, parent: []const u8) bool {
    if (std.mem.eql(u8, child, parent)) return true;
    if (!std.mem.startsWith(u8, child, parent)) return false;
    if (parent.len == 0 or child.len <= parent.len) return false;
    return child[parent.len] == std.fs.path.sep;
}

fn destinationForSource(arena: std.mem.Allocator, dst: []const u8, src: []const u8, parents: bool) ![:0]const u8 {
    const name = if (parents) blk: {
        var trimmed = std.mem.trimStart(u8, src, "/\\");
        while (std.mem.startsWith(u8, trimmed, "./")) trimmed = trimmed[2..];
        break :blk trimmed;
    } else std.fs.path.basename(src);
    const buf = try arena.alloc(u8, dst.len + 1 + name.len + 1);
    return try std.fmt.bufPrintZ(buf, "{s}/{s}", .{ dst, name });
}

fn printUsage(io: Io) !void {
    const se = Io.File.stderr();
    var sb: [1024]u8 = undefined;
    var sw: Io.File.Writer = .init(se, io, &sb);
    try sw.interface.writeAll("zcp - dynamic parallel copy\nUsage: zcp [OPTIONS] <src>... <dst>\n       zcp config <init|show|path> [--config PATH] [--force]\nOptions: -j N -t DIR -e GLOB -p -n -u -f -i -b -r -l -P -H -L --parents --backup=MODE --preserve=xattr --reflink=WHEN --resume --atomic --attributes-only --remove-destination --dry-run --config PATH --no-config\n");
    try sw.interface.flush();
}
