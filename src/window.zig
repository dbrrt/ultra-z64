//! Show a presented frame. The library does not import this module.

const builtin = @import("builtin");

pub const Pixel = struct { r: u8, g: u8, b: u8, a: u8 };

pub const OpenError = error{ Unsupported, Empty, Failed };

pub fn open(pixels: []const Pixel, width: u32, height: u32) OpenError!void {
    if (width == 0 or height == 0 or pixels.len < width * height) return error.Empty;
    return switch (builtin.os.tag) {
        .macos => @import("window_mac.zig").open(pixels, width, height),
        else => error.Unsupported,
    };
}
