const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");

const BAR_WIDTH = 30;

pub fn render(io: Io, progress: *types.Progress) !void {
    const stderr_file = Io.File.stderr();
    var stderr_buf: [1024]u8 = undefined;
    var stderr_writer: Io.File.Writer = .init(stderr_file, io, &stderr_buf);
    const w = &stderr_writer.interface;

    const start = Io.Timestamp.now(io, .awake);

    while (true) {
        const now = Io.Timestamp.now(io, .awake);
        const elapsed_ns = start.durationTo(now).nanoseconds;
        const elapsed_s = @as(f64, @floatFromInt(elapsed_ns)) / 1_000_000_000.0;

        const done_files = progress.aggregate();
        const failed_files = progress.failed_files.load(.monotonic);
        const done_bytes = progress.aggregateBytes();
        const total_files = progress.total_files;

        const pct: f64 = if (total_files > 0)
            @as(f64, @floatFromInt(done_files)) / @as(f64, @floatFromInt(total_files)) * 100.0
        else
            0.0;

        const speed = if (elapsed_s > 0) @as(f64, @floatFromInt(done_files)) / elapsed_s else @as(f64, 0.0);
        const eta = if (speed > 0 and total_files > done_files)
            @as(f64, @floatFromInt(total_files - done_files)) / speed
        else
            @as(f64, 0.0);

        const bar_filled = @min(BAR_WIDTH, @as(usize, @intFromFloat(@max(0.0, pct) / 100.0 * BAR_WIDTH)));
        var bar_buf: [BAR_WIDTH]u8 = undefined;
        @memset(bar_buf[0..bar_filled], '=');
        if (bar_filled < BAR_WIDTH) bar_buf[bar_filled] = '>';
        const rest_start = @min(BAR_WIDTH, bar_filled + 1);
        @memset(bar_buf[rest_start..BAR_WIDTH], ' ');

        try w.print(
            "\r[{s}] {d:5.1}% | {d:>6}/{d:<6} files | {d:.1} MiB | {d} failed | {d:.0} files/s | ETA {d:.0}s  ",
            .{ bar_buf[0..BAR_WIDTH], pct, done_files, total_files, @as(f64, @floatFromInt(done_bytes)) / (1024.0 * 1024.0), failed_files, speed, @max(0.0, eta) },
        );
        try w.flush();

        if (progress.done.load(.acquire)) break;
        progress.wake.waitUncancelable(io);
    }

    try w.writeAll("\n");
    try w.flush();
}
