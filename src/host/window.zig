//! Show a presented frame. The library does not import this module.
//! The window is larger than the framebuffer. A saved frame blends each output pixel. The live window gives the framebuffer to the view, and the view scales it.
//! macOS shows the frame with AppKit. Linux shows it with GTK 4.

const std = @import("std");
const builtin = @import("builtin");

const hosted = builtin.os.tag == .macos or builtin.os.tag == .linux;
const backend = switch (builtin.os.tag) {
    .macos => @import("window_mac.zig"),
    .linux => @import("window_gtk.zig"),
    else => struct {},
};

pub const Pixel = struct { r: u8, g: u8, b: u8, a: u8 };

pub const OpenError = error{ Unsupported, Empty, Failed };

pub const unsupported_line = "cannot open a window";

pub fn scaleOf(width: u32) u32 {
    return @max(@as(u32, 1), 640 / @max(width, 1));
}

pub fn shownSize(width: u32, height: u32) struct { width: u32, height: u32 } {
    const scale = scaleOf(width);
    return .{ .width = width * scale, .height = height * scale };
}

pub fn shownPixel(pixels: []const Pixel, width: u32, x: u32, y: u32) Pixel {
    const scale = scaleOf(width);
    return pixels[(y / scale) * width + x / scale];
}

pub const Keys = struct {
    a: bool = false,
    b: bool = false,
    z: bool = false,
    start: bool = false,
    up: bool = false,
    down: bool = false,
    left: bool = false,
    right: bool = false,
    l: bool = false,
    r: bool = false,
    stick_up: bool = false,
    stick_down: bool = false,
    stick_left: bool = false,
    stick_right: bool = false,
};

pub const Pad = struct {
    buttons: u16 = 0,
    x: i8 = 0,
    y: i8 = 0,
};

pub fn padFromKeys(keys: Keys) Pad {
    var buttons: u16 = 0;
    if (keys.a) buttons |= 0x8000;
    if (keys.b) buttons |= 0x4000;
    if (keys.z) buttons |= 0x2000;
    if (keys.start) buttons |= 0x1000;
    if (keys.up) buttons |= 0x0800;
    if (keys.down) buttons |= 0x0400;
    if (keys.left) buttons |= 0x0200;
    if (keys.right) buttons |= 0x0100;
    if (keys.l) buttons |= 0x0020;
    if (keys.r) buttons |= 0x0010;
    return .{
        .buttons = buttons,
        .x = axis(keys.stick_right, keys.stick_left),
        .y = axis(keys.stick_up, keys.stick_down),
    };
}

fn axis(positive: bool, negative: bool) i8 {
    if (positive == negative) return 0;
    return if (positive) 80 else -80;
}

/// Path chosen from File → Open ROM. Valid until the next choice.
pub fn takeRom() ?[]const u8 {
    if (!hosted) return null;
    return backend.takeRom();
}

pub fn inform(title: [*:0]const u8, body: [*:0]const u8) void {
    if (!hosted) return;
    backend.inform(title, body);
}

/// Frames a second the cartridge presents. The Linux window holds each frame that long. The macOS window does not hold a frame.
pub fn setRate(hz: u32) void {
    if (builtin.os.tag != .linux) return;
    backend.setRate(hz);
}

/// Keep an empty window up until the caller loads a cartridge. False means it was closed.
pub fn idle() bool {
    if (!hosted) return false;
    if (!backend.alive()) {
        var blank: [320 * 240]Pixel = undefined;
        @memset(&blank, .{ .r = 0, .g = 0, .b = 0, .a = 255 });
        return showLive(&blank, 320, 240);
    }
    return backend.pumpFor(0.05);
}

/// Show one frame and pump the window. False means the window is gone or this system has none.
pub fn showLive(pixels: []const Pixel, width: u32, height: u32) bool {
    if (width == 0 or height == 0 or pixels.len < width * height) return true;
    if (!hosted) return false;
    const size = shownSize(width, height);
    backend.paint(std.mem.sliceAsBytes(pixels), width, height, size.width, size.height) catch return false;
    return backend.pump();
}

/// Which key holds each control. A code names a place on the keyboard, so the layout does not move the pad.
const Codes = struct {
    a: u16,
    b: u16,
    z: u16,
    start: u16,
    up: u16,
    down: u16,
    left: u16,
    right: u16,
    l: u16,
    r: u16,
    stick_up: u16,
    stick_down: u16,
    stick_left: u16,
    stick_right: u16,
};

/// macOS virtual key codes.
const mac_codes = Codes{
    .a = 7,
    .b = 8,
    .z = 6,
    .start = 36,
    .left = 123,
    .right = 124,
    .down = 125,
    .up = 126,
    .l = 12,
    .r = 14,
    .stick_left = 0,
    .stick_down = 1,
    .stick_right = 2,
    .stick_up = 13,
};

/// X11 and Wayland report the evdev code plus 8.
const linux_codes = Codes{
    .a = 53,
    .b = 54,
    .z = 52,
    .start = 36,
    .left = 113,
    .right = 114,
    .down = 116,
    .up = 111,
    .l = 24,
    .r = 26,
    .stick_left = 38,
    .stick_down = 39,
    .stick_right = 40,
    .stick_up = 25,
};

pub fn livePad() Pad {
    if (!hosted) return .{};
    const codes = if (builtin.os.tag == .macos) mac_codes else linux_codes;
    return padFromKeys(.{
        .a = backend.keyDown(codes.a),
        .b = backend.keyDown(codes.b),
        .z = backend.keyDown(codes.z),
        .start = backend.keyDown(codes.start),
        .left = backend.keyDown(codes.left),
        .right = backend.keyDown(codes.right),
        .down = backend.keyDown(codes.down),
        .up = backend.keyDown(codes.up),
        .l = backend.keyDown(codes.l),
        .r = backend.keyDown(codes.r),
        .stick_left = backend.keyDown(codes.stick_left),
        .stick_down = backend.keyDown(codes.stick_down),
        .stick_right = backend.keyDown(codes.stick_right),
        .stick_up = backend.keyDown(codes.stick_up),
    });
}

pub fn open(pixels: []const Pixel, width: u32, height: u32) OpenError!void {
    if (width == 0 or height == 0 or pixels.len < width * height) return error.Empty;
    const size = shownSize(width, height);
    switch (builtin.os.tag) {
        .macos => {
            const bmp = bitmap(pixels, width, height) orelse return error.Failed;
            return backend.show(bmp, size.width, size.height);
        },
        // GTK blends the frame when it scales it, so the frame goes in as it is.
        .linux => return backend.show(std.mem.sliceAsBytes(pixels), width, height, size.width, size.height),
        else => return error.Unsupported,
    }
}

const Place = struct { i: u32, f: u32, j: u32 };

/// Where an output pixel lands in the source. `f` is the mix toward the next source pixel, out of 256.
fn place(p: u32, scale: u32, limit: u32) Place {
    const numer = @as(i32, @intCast(p)) * 2 + 1 - @as(i32, @intCast(scale));
    const denom: i32 = @intCast(scale * 2);
    var pos = @divFloor(numer * 256, denom);
    const max = @as(i32, @intCast(limit - 1)) * 256;
    if (pos < 0) pos = 0;
    if (pos > max) pos = max;
    const i: u32 = @intCast(@divFloor(pos, 256));
    const f: u32 = @intCast(pos - @as(i32, @intCast(i)) * 256);
    return .{ .i = i, .f = f, .j = if (i + 1 < limit) i + 1 else i };
}

fn mix(a: u8, b: u8, t: u32) u8 {
    return @intCast((@as(u32, a) * (256 - t) + @as(u32, b) * t) >> 8);
}

fn mixPixel(a: Pixel, b: Pixel, t: u32) Pixel {
    return .{
        .r = mix(a.r, b.r, t),
        .g = mix(a.g, b.g, t),
        .b = mix(a.b, b.b, t),
        .a = mix(a.a, b.a, t),
    };
}

fn sample(pixels: []const Pixel, width: u32, height: u32, x: u32, y: u32, scale: u32) Pixel {
    const px = place(x, scale, width);
    const py = place(y, scale, height);
    const row0 = py.i * width;
    const row1 = py.j * width;
    const top = mixPixel(pixels[row0 + px.i], pixels[row0 + px.j], px.f);
    const bot = mixPixel(pixels[row1 + px.i], pixels[row1 + px.j], px.f);
    return mixPixel(top, bot, py.f);
}

fn bitmap(pixels: []const Pixel, width: u32, height: u32) ?[]u8 {
    const scale = scaleOf(width);
    const out_w = width * scale;
    const out_h = height * scale;
    const row: u32 = out_w * 3;
    const file_size: usize = 54 + @as(usize, row) * out_h;
    const buf = std.heap.page_allocator.alloc(u8, file_size) catch return null;
    @memset(buf, 0);
    buf[0] = 'B';
    buf[1] = 'M';
    std.mem.writeInt(u32, buf[2..6], @intCast(file_size), .little);
    std.mem.writeInt(u32, buf[10..14], 54, .little);
    std.mem.writeInt(u32, buf[14..18], 40, .little);
    std.mem.writeInt(i32, buf[18..22], @intCast(out_w), .little);
    std.mem.writeInt(i32, buf[22..26], @intCast(out_h), .little);
    std.mem.writeInt(u16, buf[26..28], 1, .little);
    std.mem.writeInt(u16, buf[28..30], 24, .little);
    var y: u32 = 0;
    while (y < out_h) : (y += 1) {
        var x: u32 = 0;
        while (x < out_w) : (x += 1) {
            const pixel = sample(pixels, width, height, x, y, scale);
            const dst_y = out_h - 1 - y;
            const at: usize = 54 + @as(usize, dst_y) * row + x * 3;
            buf[at] = pixel.b;
            buf[at + 1] = pixel.g;
            buf[at + 2] = pixel.r;
        }
    }
    return buf;
}

test "a doubled frame blends the rows instead of copying them" {
    const pixels = [_]Pixel{
        .{ .r = 0, .g = 0, .b = 0, .a = 255 },
        .{ .r = 0, .g = 0, .b = 0, .a = 255 },
        .{ .r = 200, .g = 100, .b = 50, .a = 255 },
        .{ .r = 200, .g = 100, .b = 50, .a = 255 },
    };
    // width 2, scale is 320. The output row on the boundary is neither source row.
    const scale = scaleOf(2);
    const boundary = sample(&pixels, 2, 2, 0, scale, scale);
    try std.testing.expect(boundary.r > 0 and boundary.r < 200);
}

test "held keys are the controller" {
    const pad = padFromKeys(.{
        .a = true,
        .up = true,
        .stick_up = true,
        .stick_left = true,
    });
    try std.testing.expectEqual(@as(u16, 0x8800), pad.buttons);
    try std.testing.expectEqual(@as(i8, 80), pad.y);
    try std.testing.expectEqual(@as(i8, -80), pad.x);
    const still = padFromKeys(.{ .stick_up = true, .stick_down = true });
    try std.testing.expectEqual(@as(i8, 0), still.y);
}
