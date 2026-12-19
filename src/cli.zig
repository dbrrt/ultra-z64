const std = @import("std");
const builtin = @import("builtin");
const ultra_z64 = @import("ultra_z64");
const window = @import("host/window.zig");

pub fn main(init: std.process.Init) void {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch {
        fail(init.io, "error");
    };
    var out_buf: [1024]u8 = undefined;
    var err_buf: [256]u8 = undefined;
    var stdout_file = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    var stderr_file = std.Io.File.stderr().writerStreaming(init.io, &err_buf);
    const code = run(init.io, init.gpa, args, &stdout_file.interface, &stderr_file.interface);
    stdout_file.interface.flush() catch {};
    stderr_file.interface.flush() catch {};
    std.process.exit(code);
}

fn fail(io: std.Io, message: []const u8) noreturn {
    var line_buf: [128]u8 = undefined;
    const line = std.fmt.bufPrint(&line_buf, "ultra-z64: {s}\n", .{message}) catch "ultra-z64: error\n";
    std.Io.File.stderr().writeStreamingAll(io, line) catch {};
    std.process.exit(1);
}

fn run(
    io: std.Io,
    gpa: std.mem.Allocator,
    args: []const []const u8,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) u8 {
    if (args.len < 2) return errorLine(stderr, "missing command");
    const cmd = args[1];
    if (std.mem.eql(u8, cmd, "--version")) {
        stdout.writeAll("ultra-z64 0.0.0\n") catch return 1;
        return 0;
    }
    if (std.mem.eql(u8, cmd, "--help")) {
        stdout.writeAll("ultra-z64 window\nultra-z64 header FILE\nultra-z64 demo --frames 1 --window\nultra-z64 run FILE --frames N --out FRAME.ppm\nultra-z64 run FILE --frames N --window\n") catch return 1;
        return 0;
    }
    if (std.mem.eql(u8, cmd, "window")) return windowCommand(io, gpa, stderr);
    if (std.mem.eql(u8, cmd, "demo")) return demoCommand(io, gpa, args, stderr);
    if (std.mem.eql(u8, cmd, "run")) return runCommand(io, gpa, args, stderr);
    if (!std.mem.eql(u8, cmd, "header")) return errorLine(stderr, "unknown command");
    if (args.len < 3) return errorLine(stderr, "missing path");

    const bytes = std.Io.Dir.cwd().readFileAlloc(io, args[2], gpa, .limited(ultra_z64.default_limit + 1)) catch |err| {
        const message = if (err == error.StreamTooLong) "image exceeds limit" else "cannot read file";
        return errorLine(stderr, message);
    };
    defer gpa.free(bytes);

    var image = ultra_z64.restore(gpa, bytes, ultra_z64.default_limit) catch {
        return errorLine(stderr, "rejected image");
    };
    defer image.deinit(gpa);
    const text = ultra_z64.formatReport(gpa, image) catch return errorLine(stderr, "error");
    defer gpa.free(text);
    stdout.writeAll(text) catch return 1;
    return 0;
}

const Budget = struct { frames: ?u32, instructions: ?u32 };

/// A window that was not given an instruction count keeps running. A full field is 781200 retired instructions, so the two-million default would stop during the third blank.
fn runBudget(show_window: bool, frames: ?u32, instructions: ?u32) Budget {
    var blanks = frames;
    var budget = instructions;
    if (budget == null and !show_window) budget = 2_000_000;
    if (show_window and blanks == null) blanks = std.math.maxInt(u32);
    return .{ .frames = blanks, .instructions = budget };
}

fn runCommand(io: std.Io, gpa: std.mem.Allocator, args: []const []const u8, stderr: *std.Io.Writer) u8 {
    if (args.len < 3) return errorLine(stderr, "missing path");
    var frames: ?u32 = null;
    var instructions: ?u32 = null;
    var out_path: ?[]const u8 = null;
    var show_window = false;
    var identity: ?u32 = null;
    var memory: ?u32 = null;
    var video: ?ultra_z64.boot.Video = null;
    var index: usize = 3;
    while (index < args.len) : (index += 1) {
        const flag = args[index];
        if (std.mem.eql(u8, flag, "--window")) {
            show_window = true;
            continue;
        }
        if (index + 1 >= args.len) return errorLine(stderr, "missing value");
        index += 1;
        const value = args[index];
        if (std.mem.eql(u8, flag, "--frames")) {
            frames = std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad frame count");
        } else if (std.mem.eql(u8, flag, "--instructions")) {
            instructions = std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad instruction budget");
        } else if (std.mem.eql(u8, flag, "--out")) {
            out_path = value;
        } else if (std.mem.eql(u8, flag, "--cic")) {
            identity = if (std.mem.eql(u8, value, "homebrew")) 0 else std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad cic");
        } else if (std.mem.eql(u8, flag, "--memory")) {
            const mib = std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad memory size");
            memory = mib * 0x100000;
        } else if (std.mem.eql(u8, flag, "--video")) {
            video = if (std.mem.eql(u8, value, "pal"))
                .pal
            else if (std.mem.eql(u8, value, "mpal"))
                .mpal
            else if (std.mem.eql(u8, value, "ntsc"))
                .ntsc
            else
                return errorLine(stderr, "bad video standard");
        } else return errorLine(stderr, "unknown option");
    }
    const budget = runBudget(show_window, frames, instructions);
    if (budget.frames == null and budget.instructions == null) return errorLine(stderr, "missing budget");
    if (out_path == null and !show_window) return errorLine(stderr, "missing --out or --window");
    frames = budget.frames;
    instructions = budget.instructions;
    return play(io, gpa, args[2], identity, memory, video, frames, instructions, out_path, show_window, stderr);
}

fn windowCommand(io: std.Io, gpa: std.mem.Allocator, stderr: *std.Io.Writer) u8 {
    var opened = false;
    while (true) {
        if (!window.idle()) return if (opened) 0 else errorLine(stderr, window.unsupported_line);
        opened = true;
        if (window.takeRom()) |picked| {
            const path = std.heap.page_allocator.dupe(u8, picked) catch return errorLine(stderr, "error");
            defer std.heap.page_allocator.free(path);
            const budget = runBudget(true, null, null);
            return play(io, gpa, path, null, null, null, budget.frames, budget.instructions, null, true, stderr);
        }
    }
}

fn play(
    io: std.Io,
    gpa: std.mem.Allocator,
    rom: []const u8,
    identity: ?u32,
    memory: ?u32,
    video: ?ultra_z64.boot.Video,
    frames: ?u32,
    instructions: ?u32,
    out_path: ?[]const u8,
    show_window: bool,
    stderr: *std.Io.Writer,
) u8 {
    const rom_path = std.heap.page_allocator.dupe(u8, rom) catch return errorLine(stderr, "error");
    defer std.heap.page_allocator.free(rom_path);
    var rom_buf = rom_path;
    defer if (rom_buf.ptr != rom_path.ptr) std.heap.page_allocator.free(rom_buf);
    while (true) {
        const bytes = std.Io.Dir.cwd().readFileAlloc(io, rom_buf, gpa, .limited(ultra_z64.default_limit + 1)) catch |err| {
            const message = if (err == error.StreamTooLong) "image exceeds limit" else "cannot read file";
            if (show_window and rom_buf.ptr != rom_path.ptr) {
                window.inform("ultra-z64", message);
                std.heap.page_allocator.free(rom_buf);
                rom_buf = rom_path;
                continue;
            }
            return errorLine(stderr, message);
        };
        defer gpa.free(bytes);
        var image = ultra_z64.restore(gpa, bytes, ultra_z64.default_limit) catch {
            if (show_window and rom_buf.ptr != rom_path.ptr) {
                window.inform("ultra-z64", "rejected image");
                std.heap.page_allocator.free(rom_buf);
                rom_buf = rom_path;
                continue;
            }
            return errorLine(stderr, "rejected image");
        };
        defer image.deinit(gpa);
        const guessed = ultra_z64.boot.guess(image.bytes);
        const cic = identity orelse guessed.identity;
        const rdram = memory orelse guessed.memory;
        const standard = video orelse guessed.video;
        if (show_window) window.setRate(if (standard == .pal) 50 else 60);
        var gate = Live{};
        defer if (gate.next_rom) |picked| std.heap.page_allocator.free(picked);
        var frame = if (show_window)
            ultra_z64.run.watch(gpa, image.bytes, cic, standard, rdram, frames, instructions, gate.host()) catch {
                return errorLine(stderr, "run failed");
            }
        else
            ultra_z64.run.launch(gpa, image.bytes, cic, standard, rdram, frames, instructions) catch {
                return errorLine(stderr, "run failed");
            };
        defer frame.deinit(gpa);
        if (gate.unsupported) return errorLine(stderr, window.unsupported_line);
        if (gate.next_rom) |picked| {
            const copy = std.heap.page_allocator.dupe(u8, picked) catch return errorLine(stderr, "error");
            if (rom_buf.ptr != rom_path.ptr) std.heap.page_allocator.free(rom_buf);
            rom_buf = copy;
            @import("audio/speaker.zig").reset();
            continue;
        }
        if (frame.stopped) {
            var msg_buf: [32]u8 = undefined;
            const msg = std.fmt.bufPrint(msg_buf[0 .. msg_buf.len - 1], "stopped at 0x{x:0>8}", .{@as(u32, @truncate(frame.pc))}) catch unreachable;
            msg_buf[msg.len] = 0;
            if (show_window) window.inform("ultra-z64", msg_buf[0..msg.len :0].ptr);
            return errorLine(stderr, msg);
        }
        return emitFrame(io, gpa, frame, out_path, false, stderr);
    }
}

const Live = struct {
    unsupported: bool = false,
    opened: bool = false,
    next_rom: ?[]u8 = null,

    fn host(self: *Live) ultra_z64.run.Host {
        return .{ .ptr = self, .show = show, .pad = pad, .audio = hear };
    }

    fn show(ptr: *anyopaque, pixels: []const ultra_z64.run.Rgba, width: u32, height: u32) bool {
        const live: *Live = @ptrCast(@alignCast(ptr));
        const view = std.mem.bytesAsSlice(window.Pixel, std.mem.sliceAsBytes(pixels));
        const ok = window.showLive(view, width, height);
        if (window.takeRom()) |picked| {
            const copy = std.heap.page_allocator.dupe(u8, picked) catch return ok;
            if (live.next_rom) |old| std.heap.page_allocator.free(old);
            live.next_rom = copy;
            return false;
        }
        if (ok) live.opened = true else live.unsupported = !live.opened;
        return ok;
    }

    fn hear(_: *anyopaque, samples: []const u8, period: u32) void {
        @import("audio/speaker.zig").submit(samples, period);
    }

    fn pad(_: *anyopaque) ultra_z64.run.Pad {
        const held = window.livePad();
        return .{ .buttons = held.buttons, .x = held.x, .y = held.y };
    }
};

fn demoCommand(io: std.Io, gpa: std.mem.Allocator, args: []const []const u8, stderr: *std.Io.Writer) u8 {
    var frames: ?u32 = 1;
    var instructions: ?u32 = 10_000;
    var out_path: ?[]const u8 = null;
    var show_window = false;
    var index: usize = 2;
    while (index < args.len) : (index += 1) {
        const flag = args[index];
        if (std.mem.eql(u8, flag, "--window")) {
            show_window = true;
            continue;
        }
        if (index + 1 >= args.len) return errorLine(stderr, "missing value");
        index += 1;
        const value = args[index];
        if (std.mem.eql(u8, flag, "--frames")) {
            frames = std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad frame count");
        } else if (std.mem.eql(u8, flag, "--instructions")) {
            instructions = std.fmt.parseInt(u32, value, 10) catch return errorLine(stderr, "bad instruction budget");
        } else if (std.mem.eql(u8, flag, "--out")) {
            out_path = value;
        } else return errorLine(stderr, "unknown option");
    }
    if (out_path == null and !show_window) show_window = true;
    const image = ultra_z64.run.rectangleImage(gpa) catch return errorLine(stderr, "error");
    defer gpa.free(image);
    var frame = ultra_z64.run.launch(gpa, image, 0, .ntsc, ultra_z64.machine.rdram_4mib, frames, instructions) catch {
        return errorLine(stderr, "run failed");
    };
    defer frame.deinit(gpa);
    return emitFrame(io, gpa, frame, out_path, show_window, stderr);
}

fn emitFrame(
    io: std.Io,
    gpa: std.mem.Allocator,
    frame: ultra_z64.run.Outcome,
    out_path: ?[]const u8,
    show_window: bool,
    stderr: *std.Io.Writer,
) u8 {
    if (out_path) |out| {
        const ppm = ppmBytes(gpa, frame.width, frame.height, frame.pixels) catch return errorLine(stderr, "error");
        defer gpa.free(ppm);
        var file = std.Io.Dir.cwd().createFile(io, out, .{}) catch return errorLine(stderr, "cannot write file");
        defer file.close(io);
        file.writeStreamingAll(io, ppm) catch return errorLine(stderr, "cannot write file");
    }
    if (show_window) {
        if (frame.width == 0 or frame.height == 0) return errorLine(stderr, "empty frame");
        const view = gpa.alloc(window.Pixel, frame.pixels.len) catch return errorLine(stderr, "error");
        defer gpa.free(view);
        for (frame.pixels, view) |src, *dst| dst.* = .{ .r = src.r, .g = src.g, .b = src.b, .a = src.a };
        window.open(view, frame.width, frame.height) catch return errorLine(stderr, window.unsupported_line);
    }
    return 0;
}

fn ppmBytes(allocator: std.mem.Allocator, width: u32, height: u32, pixels: []const ultra_z64.run.Rgba) ![]u8 {
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(allocator);
    try list.print(allocator, "P6\n{d} {d}\n255\n", .{ width, height });
    for (pixels) |pixel| {
        try list.append(allocator, pixel.r);
        try list.append(allocator, pixel.g);
        try list.append(allocator, pixel.b);
    }
    return list.toOwnedSlice(allocator);
}

fn errorLine(stderr: *std.Io.Writer, message: []const u8) u8 {
    stderr.print("ultra-z64: {s}\n", .{message}) catch return 1;
    return 1;
}

fn exePath() []const u8 {
    return @import("build_options").ultra_z64_exe;
}

test "header command prints the big-endian fixture" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var bytes: [64]u8 = @splat(0);
    std.mem.writeInt(u32, bytes[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, bytes[4..8], 0x0000000F, .big);
    std.mem.writeInt(u32, bytes[8..12], 0x80000400, .big);
    @memcpy(bytes[0x20..0x28], "HOMEBREW");
    @memset(bytes[0x28..0x34], ' ');
    @memcpy(bytes[0x3B..0x3F], "NEDE");

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "cart.z64", .data = &bytes });
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const path = try std.fmt.allocPrint(allocator, "{s}/cart.z64", .{path_buf[0..path_len]});
    defer allocator.free(path);

    const result = try std.process.run(allocator, io, .{
        .argv = &.{ exePath(), "header", path },
    });
    defer allocator.free(result.stdout);
    defer allocator.free(result.stderr);
    try std.testing.expect(result.term == .exited and result.term.exited == 0);
    var expected_buf: [256]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buf,
        \\bus: 0x80371240
        \\clock: 0x0000000F
        \\entry: 0x80000400
        \\sdk: 0x00000000
        \\check: 0x0000000000000000
        \\title: {s}
        \\code: NEDE
        \\version: 0x00
        \\order: big
        \\bytes: 64
        \\
    , .{"HOMEBREW" ++ "            "});
    try std.testing.expectEqualStrings(expected, result.stdout);
    try std.testing.expectEqualStrings("", result.stderr);
}

test "demo writes the rectangle" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const path = try std.fmt.allocPrint(allocator, "{s}/frame.ppm", .{path_buf[0..path_len]});
    defer allocator.free(path);
    const result = try std.process.run(allocator, io, .{
        .argv = &.{ exePath(), "demo", "--frames", "1", "--out", path },
    });
    defer allocator.free(result.stdout);
    defer allocator.free(result.stderr);
    try std.testing.expect(result.term == .exited and result.term.exited == 0);
    const ppm = try std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(4096));
    defer allocator.free(ppm);
    try std.testing.expect(std.mem.startsWith(u8, ppm, "P6\n8 8\n255\n"));
    try std.testing.expectEqual(@as(u8, 255), ppm[ppm.len - 192]);
    try std.testing.expectEqual(@as(u8, 0), ppm[ppm.len - 191]);
}

test "a stopped run prints the pc and exits 1" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    const image = try ultra_z64.run.stopImage(allocator);
    defer allocator.free(image);
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "stop.z64", .data = image });
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const cart = try std.fmt.allocPrint(allocator, "{s}/stop.z64", .{path_buf[0..path_len]});
    defer allocator.free(cart);
    const out = try std.fmt.allocPrint(allocator, "{s}/frame.ppm", .{path_buf[0..path_len]});
    defer allocator.free(out);
    const result = try std.process.run(allocator, io, .{
        .argv = &.{ exePath(), "run", cart, "--cic", "homebrew", "--frames", "1", "--instructions", "100", "--out", out },
    });
    defer allocator.free(result.stdout);
    defer allocator.free(result.stderr);
    try std.testing.expect(result.term == .exited and result.term.exited == 1);
    try std.testing.expectEqualStrings("ultra-z64: stopped at 0x80000404\n", result.stderr);
}

test "the window shows the rectangle pixels and does not open an empty frame" {
    const allocator = std.testing.allocator;
    const image = try ultra_z64.run.rectangleImage(allocator);
    defer allocator.free(image);
    var frame = try ultra_z64.run.launch(allocator, image, 0, .ntsc, ultra_z64.machine.rdram_4mib, 1, 10_000);
    defer frame.deinit(allocator);
    const view = try allocator.alloc(window.Pixel, frame.pixels.len);
    defer allocator.free(view);
    for (frame.pixels, view) |src, *dst| dst.* = .{ .r = src.r, .g = src.g, .b = src.b, .a = src.a };

    const size = window.shownSize(frame.width, frame.height);
    try std.testing.expectEqual(@as(u32, 640), size.width);
    try std.testing.expectEqual(@as(u32, 640), size.height);
    const red = window.shownPixel(view, frame.width, 0, 0);
    try std.testing.expectEqual(@as(u8, 255), red.r);
    try std.testing.expectEqual(@as(u8, 0), red.g);
    try std.testing.expectEqual(@as(u8, 0), red.b);
    const still = window.shownPixel(view, frame.width, 79, 0);
    try std.testing.expectEqual(@as(u8, 255), still.r);
    const green = window.shownPixel(view, frame.width, 0, 80);
    try std.testing.expectEqual(@as(u8, 0), green.r);
    try std.testing.expectEqual(@as(u8, 255), green.g);
    try std.testing.expectError(error.Empty, window.open(view, 0, 0));
    try std.testing.expectEqualStrings("cannot open a window", window.unsupported_line);
    // macOS and Linux would open the window here and wait for it to close.
    switch (builtin.os.tag) {
        .macos, .linux => {},
        else => try std.testing.expectError(error.Unsupported, window.open(view, frame.width, frame.height)),
    }
}

test "a window run is not cut off after two blanks" {
    const open = runBudget(true, null, null);
    try std.testing.expect(open.instructions == null);
    try std.testing.expect(open.frames.? > 2);
    const filed = runBudget(false, 1, null);
    try std.testing.expectEqual(@as(?u32, 2_000_000), filed.instructions);
    const counted = runBudget(true, 80, null);
    try std.testing.expectEqual(@as(?u32, 80), counted.frames);
    try std.testing.expect(counted.instructions == null);
}
