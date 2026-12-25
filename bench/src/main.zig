//! Times a cartridge from its first instruction. Prints the milliseconds of each 60 frames, one number per line.

const std = @import("std");
const ultra_z64 = @import("ultra_z64");

const group = 60;

const Watch = struct {
    io: std.Io,
    out: *std.Io.Writer,
    last: std.Io.Timestamp,
    frames: u32 = 0,

    fn show(ptr: *anyopaque, _: []const ultra_z64.run.Rgba, _: u32, _: u32) bool {
        const watch: *Watch = @ptrCast(@alignCast(ptr));
        watch.frames += 1;
        if (watch.frames % group != 0) return true;
        const now = std.Io.Clock.awake.now(watch.io);
        const ns = watch.last.durationTo(now).nanoseconds;
        watch.last = now;
        watch.out.print("{d:.3}\n", .{@as(f64, @floatFromInt(ns)) / 1e6}) catch return false;
        return true;
    }

    fn pad(_: *anyopaque) ultra_z64.run.Pad {
        return .{};
    }
};

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 3) {
        std.debug.print("usage: bench FILE FRAMES\n", .{});
        std.process.exit(1);
    }
    const frames = try std.fmt.parseInt(u32, args[2], 10);
    const bytes = try std.Io.Dir.cwd().readFileAlloc(init.io, args[1], init.gpa, .limited(ultra_z64.default_limit + 1));
    defer init.gpa.free(bytes);
    var image = try ultra_z64.restore(init.gpa, bytes, ultra_z64.default_limit);
    defer image.deinit(init.gpa);
    const guess = ultra_z64.boot.guess(image.bytes);

    var buffer: [4096]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    var watch: Watch = .{ .io = init.io, .out = &stdout.interface, .last = std.Io.Clock.awake.now(init.io) };
    var outcome = try ultra_z64.run.watch(init.gpa, image.bytes, guess.identity, guess.video, guess.memory, frames, null, .{
        .ptr = &watch,
        .show = Watch.show,
        .pad = Watch.pad,
    });
    defer outcome.deinit(init.gpa);
    try stdout.interface.flush();
    if (outcome.stopped) return error.Stopped;
}
