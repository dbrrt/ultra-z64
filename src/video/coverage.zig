//! How much of each 16-bit pixel the last surface covers, in eighths. The console keeps this in memory bits the CPU never sees.
//! The plane holds one byte per 16-bit word of memory. Bits 2:0 are the missing eighths, so 0 is a whole pixel.
//! Bits 7:3 check the pixel's value. When something else writes the pixel the check fails, and the pixel counts as whole.

const std = @import("std");

pub const whole: u8 = 0;

pub fn pack(pixel: u16, eighths: u32) u8 {
    if (eighths >= 8) return whole;
    return @intCast(check(pixel) << 3 | (8 - eighths));
}

/// Covered eighths of a pixel, 1 through 8.
pub fn of(entry: u8, pixel: u16) u32 {
    if (entry == whole or entry >> 3 != check(pixel)) return 8;
    return 8 - @as(u32, entry & 7);
}

fn check(pixel: u16) u32 {
    const p: u32 = pixel;
    return (p ^ p >> 5 ^ p >> 10) & 31;
}

/// The four subpixel rows of one scanline, as 16.16 spans. Each row samples two points, and the odd rows sit a quarter pixel to the right.
/// A point on a shared edge belongs to one side only, so two triangles that share it add up to a whole pixel.
pub const Rows = struct {
    left: [4]i64 = @splat(0),
    right: [4]i64 = @splat(0),

    pub fn eighths(self: *const Rows, x: i32) u32 {
        var sum: u32 = 0;
        for (self.left, self.right, 0..) |left, right, k| {
            const first = (@as(i64, x) << 16) + @as(i64, @intCast(k & 1)) * 0x4000;
            const second = first + 0x8000;
            sum += @intFromBool(first >= left and first < right);
            sum += @intFromBool(second >= left and second < right);
        }
        return sum;
    }

    /// The pixels from `first` up to `end` are covered on every row.
    pub fn solid(self: *const Rows) struct { first: i64, end: i64 } {
        const left = std.mem.max(i64, &self.left);
        const right = std.mem.min(i64, &self.right);
        return .{ .first = (left + 0xFFFF) >> 16, .end = right >> 16 };
    }
};

test "a pixel written by something else counts as whole" {
    try std.testing.expectEqual(@as(u32, 3), of(pack(0xF801, 3), 0xF801));
    try std.testing.expectEqual(@as(u32, 8), of(pack(0xF801, 3), 0x07C1));
    try std.testing.expectEqual(@as(u32, 8), of(pack(0xF801, 8), 0xF801));
}

test "two spans that share an edge cover every pixel once" {
    var seam: i64 = 0x10000;
    while (seam < 0x30000) : (seam += 0x1234) {
        const near = Rows{ .left = @splat(0), .right = .{ seam, seam + 0x700, seam + 0xE00, seam + 0x1500 } };
        const far = Rows{ .left = near.right, .right = @splat(0x50000) };
        var x: i32 = 0;
        while (x < 5) : (x += 1) try std.testing.expectEqual(@as(u32, 8), near.eighths(x) + far.eighths(x));
        const inner = far.solid();
        x = @intCast(inner.first);
        while (x < inner.end) : (x += 1) try std.testing.expectEqual(@as(u32, 8), far.eighths(x));
    }
}
