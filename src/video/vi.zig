//! Video interface. Horizontal scale 0x200 is one framebuffer pixel per output pixel.
//! Vertical scale 0x400 is one framebuffer line per output line. 16-bit and 32-bit frames.
//! A matching line latches the video interrupt until the line register is written.

const mi_mod = @import("../bus/mi.zig");
const cop0_mod = @import("../cpu/cop0.zig");
const coverage_mod = @import("coverage.zig");

pub const Rgba = struct { r: u8, g: u8, b: u8, a: u8 };

pub const PresentError = error{ BadMode, BadScale, BadRange, PastMemory };

pub const Vi = struct {
    control: u32 = 0,
    origin: u32 = 0,
    width: u32 = 0,
    interrupt: u32 = 0,
    line: u32 = 0,
    burst: u32 = 0,
    vsync: u32 = 0,
    hsync: u32 = 0,
    leap: u32 = 0,
    vburst: u32 = 0,
    hrange: u32 = 0,
    vrange: u32 = 0,
    hscale: u32 = 0,
    vscale: u32 = 0,

    pub fn read(self: *const Vi, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.control,
            0x04 => self.origin,
            0x08 => self.width,
            0x0C => self.interrupt,
            0x10 => self.line,
            0x14 => self.burst,
            0x18 => self.vsync,
            0x1C => self.hsync,
            0x20 => self.leap,
            0x24 => self.hrange,
            0x28 => self.vrange,
            0x2C => self.vburst,
            0x30 => self.hscale,
            0x34 => self.vscale,
            else => if (offset < 0x38) 0 else null,
        };
    }

    pub fn write(self: *Vi, mi: *mi_mod.Mi, cop0: *cop0_mod.Cop0, offset: u32, value: u32) bool {
        switch (offset) {
            0x00 => self.control = value,
            0x04 => self.origin = value & 0xFFFFFF,
            0x08 => self.width = value,
            0x0C => self.interrupt = value,
            0x10 => {
                mi.pending &= ~mi_mod.Mi.vi_bit;
                mi.sync(cop0);
            },
            0x14 => self.burst = value,
            0x18 => {
                // The beam is already moving when the game programs a full field. Starting at the top would raise the line-2 interrupt a few thousand instructions later, before the event queue exists.
                if (self.vsync == 0 and value >= 525) self.line = value / 2;
                self.vsync = value;
            },
            0x1C => self.hsync = value,
            0x20 => self.leap = value,
            0x24 => self.hrange = value,
            0x28 => self.vrange = value,
            0x2C => self.vburst = value,
            0x30 => self.hscale = value,
            0x34 => self.vscale = value,
            else => return offset < 0x38,
        }
        return true;
    }

    /// Half-lines in the shortest field a game shows. A fixture uses fewer.
    pub const full_field: u32 = 525;

    /// Retired instructions per scanline. A full NTSC or PAL blank keeps Count near the hardware blank. A short fixture vsync stays at 32 so earlier instruction counts still match.
    pub fn lineInstructions(vsync: u32) u32 {
        if (vsync >= full_field) return 1488;
        return 32;
    }

    /// Retired instructions in one second of full fields. 0 for a short fixture field, which has no rate.
    pub fn instructionsPerSecond(vsync: u32) u32 {
        if (vsync < full_field) return 0;
        const fields: u32 = if (vsync >= 600) 50 else 60;
        return @min(vsync, 0x3FF) * lineInstructions(vsync) * fields;
    }

    pub fn publish(self: *const Vi, mi: *mi_mod.Mi, cop0: *cop0_mod.Cop0) void {
        if (self.line == self.interrupt) mi.pending |= mi_mod.Mi.vi_bit;
        mi.sync(cop0);
    }

    pub fn geometry(self: *const Vi) PresentError!struct { width: u32, height: u32 } {
        const size = self.control & 3;
        if (size == 0) return .{ .width = 0, .height = 0 };
        if (size != 2 and size != 3) return error.BadMode;
        const start = (self.vrange >> 16) & 0x3FF;
        const end = self.vrange & 0x3FF;
        if (end <= start) return error.BadRange;
        const height = (end - start) / 2;
        if (self.width == 0 or height == 0) return error.BadRange;
        return .{ .width = self.width, .height = height };
    }

    /// An empty horizontal range shows black. Games blank the screen this way while they load, and reuse the framebuffer as working memory meanwhile.
    /// A short fixture field leaves the range at 0 and still shows its pixels.
    fn blanked(self: *const Vi) bool {
        const start = (self.hrange >> 16) & 0x3FF;
        const end = self.hrange & 0x3FF;
        return self.vsync >= full_field and end <= start;
    }

    pub fn present(self: *const Vi, rdram: []const u8, out: []Rgba) PresentError!u32 {
        return self.presentSmooth(rdram, &.{}, out);
    }

    /// `coverage` is the plane the display processor keeps, empty when it drew no smooth edge.
    pub fn presentSmooth(self: *const Vi, rdram: []const u8, coverage: []const u8, out: []Rgba) PresentError!u32 {
        if (self.control & 3 == 0) return 0;
        const geo = try self.geometry();
        const count = geo.width * geo.height;
        if (out.len < count) return error.PastMemory;
        if (self.blanked()) {
            @memset(out[0..count], .{ .r = 0, .g = 0, .b = 0, .a = 255 });
            return count;
        }
        const bpp: u32 = if (self.control & 3 == 3) 4 else 2;
        const last_y = sourceLine(self.vscale, geo.height - 1);
        const bytes = (@as(u64, last_y) * geo.width + geo.width) * bpp;
        if (@as(u64, self.origin) + bytes > rdram.len) return error.PastMemory;
        // Bits 9:8 at 2 and 3 turn the edge filter off.
        const smooth = bpp == 2 and self.control >> 8 & 3 < 2 and self.origin & 1 == 0 and coverage.len >= rdram.len / 2;
        var y: u32 = 0;
        while (y < geo.height) : (y += 1) {
            const src_y = sourceLine(self.vscale, y);
            const row = rdram[self.origin + src_y * geo.width * bpp ..][0 .. geo.width * bpp];
            const shown = out[y * geo.width ..][0..geo.width];
            if (bpp == 4) {
                for (shown, 0..) |*pixel, x| pixel.* = rgba32(row[x * 4 ..][0..4]);
            } else {
                for (shown, 0..) |*pixel, x| pixel.* = rgba16(stdRead16(row[x * 2 ..][0..2]));
                if (smooth) {
                    const frame = Frame{ .rdram = rdram, .coverage = coverage, .first = self.origin / 2, .width = geo.width, .lines = last_y + 1 };
                    frame.smoothRow(src_y, self.control & (1 << 4) != 0, shown);
                }
            }
        }
        return count;
    }
};

/// A 16-bit frame and its coverage.
const Frame = struct {
    rdram: []const u8,
    coverage: []const u8,
    /// Index of the top left pixel, in 16-bit words.
    first: usize,
    width: u32,
    lines: u32,

    /// Mixes the partly covered pixels of a line with what surrounds them. `shown` already holds the line as stored.
    /// The divot filter then takes the middle of three pixels next to an edge, which removes single stray pixels.
    fn smoothRow(self: *const Frame, line: u32, divot: bool, shown: []Rgba) void {
        const entries = self.coverage[self.first + line * self.width ..][0..self.width];
        var any: u8 = 0;
        for (entries) |entry| any |= entry;
        if (any == coverage_mod.whole) return;
        // Only whole pixels are read as neighbors and only partial ones change, so the line is filtered in place.
        for (shown, 0..) |*pixel, x| {
            const covered = self.eighths(x, line);
            if (covered < 8) pixel.* = self.mixed(pixel.*, @intCast(x), line, covered);
        }
        if (!divot or self.width < 3) return;
        var left = shown[0];
        for (1..self.width - 1) |x| {
            const center = shown[x];
            if (entries[x - 1] | entries[x] | entries[x + 1] != coverage_mod.whole and
                @min(self.eighths(x - 1, line), self.eighths(x, line), self.eighths(x + 1, line)) < 8)
            {
                const right = shown[x + 1];
                shown[x].r = middle(left.r, center.r, right.r);
                shown[x].g = middle(left.g, center.g, right.g);
                shown[x].b = middle(left.b, center.b, right.b);
            }
            left = center;
        }
    }

    fn stored(self: *const Frame, x: usize, line: u32) u16 {
        return stdRead16(self.rdram[(self.first + line * self.width + x) * 2 ..][0..2]);
    }

    fn eighths(self: *const Frame, x: usize, line: u32) u32 {
        return coverage_mod.of(self.coverage[self.first + line * self.width + x], self.stored(x, line));
    }

    /// The surroundings are the second brightest plus the second darkest of the whole neighbors, less the pixel itself.
    /// Using the second ones ignores a neighbor that stands alone.
    fn mixed(self: *const Frame, pixel: Rgba, x: i32, line: u32, covered: u32) Rgba {
        const near = [6][2]i32{ .{ -1, -1 }, .{ 1, -1 }, .{ -2, 0 }, .{ 2, 0 }, .{ -1, 1 }, .{ 1, 1 } };
        var red = Extremes.of(pixel.r);
        var green = Extremes.of(pixel.g);
        var blue = Extremes.of(pixel.b);
        for (near) |step| {
            const nx = x + step[0];
            const ny = @as(i32, @intCast(line)) + step[1];
            if (nx < 0 or ny < 0 or nx >= self.width or ny >= self.lines) continue;
            if (self.eighths(@intCast(nx), @intCast(ny)) < 8) continue;
            const other = rgba16(self.stored(@intCast(nx), @intCast(ny)));
            red.add(other.r);
            green.add(other.g);
            blue.add(other.b);
        }
        return .{
            .r = red.mix(pixel.r, covered),
            .g = green.mix(pixel.g, covered),
            .b = blue.mix(pixel.b, covered),
            .a = pixel.a,
        };
    }
};

/// The two highest and two lowest values of a channel.
const Extremes = struct {
    high: u8,
    high2: u8,
    low: u8,
    low2: u8,

    fn of(value: u8) Extremes {
        return .{ .high = value, .high2 = value, .low = value, .low2 = value };
    }

    fn add(self: *Extremes, value: u8) void {
        if (value > self.high) {
            self.high2 = self.high;
            self.high = value;
        } else if (value > self.high2) self.high2 = value;
        if (value < self.low) {
            self.low2 = self.low;
            self.low = value;
        } else if (value < self.low2) self.low2 = value;
    }

    fn mix(self: Extremes, value: u8, covered: u32) u8 {
        const around = @as(i32, self.high2) + self.low2 - 2 * @as(i32, value);
        const sum = (around * @as(i32, @intCast(8 - covered)) + 4 >> 3) + value;
        return @intCast(@min(@max(sum, 0), 255));
    }
};

fn middle(a: u8, b: u8, c: u8) u8 {
    return @max(@min(a, b), @min(@max(a, b), c));
}

/// Framebuffer line for an output line. Scale 0 keeps the older identity present used by fixtures.
fn sourceLine(vscale: u32, y: u32) u32 {
    const scale = vscale & 0xFFF;
    if (scale == 0 or scale == 0x400) return y;
    return (y * scale) >> 10;
}

/// Plain shifts and masks, so a row of these becomes vector code.
fn rgba16(pixel: u16) Rgba {
    return .{
        .r = @truncate((pixel >> 8 & 0xF8) | (pixel >> 13)),
        .g = @truncate((pixel >> 3 & 0xF8) | (pixel >> 8 & 7)),
        .b = @truncate((pixel << 2 & 0xF8) | (pixel >> 3 & 7)),
        .a = @truncate(0 -% (pixel & 1)),
    };
}

fn rgba32(bytes: []const u8) Rgba {
    return .{ .r = bytes[0], .g = bytes[1], .b = bytes[2], .a = bytes[3] };
}

fn stdRead16(bytes: *const [2]u8) u16 {
    return @import("std").mem.readInt(u16, bytes, .big);
}

test "a full field starts halfway down and a short field stays at the top" {
    const testing = @import("std").testing;
    var vi = Vi{};
    var mi = mi_mod.Mi{};
    var cop0 = cop0_mod.Cop0{};
    try testing.expect(vi.write(&mi, &cop0, 0x18, 525));
    try testing.expectEqual(@as(u32, 262), vi.line);
    try testing.expect(vi.write(&mi, &cop0, 0x18, 525));
    try testing.expectEqual(@as(u32, 262), vi.line);
    var short = Vi{};
    try testing.expect(short.write(&mi, &cop0, 0x18, 32));
    try testing.expectEqual(@as(u32, 0), short.line);
}

test "a full blank uses the longer scanline and a short one stays at 32" {
    const testing = @import("std").testing;
    try testing.expectEqual(@as(u32, 1488), Vi.lineInstructions(525));
    try testing.expectEqual(@as(u32, 1488), Vi.lineInstructions(625));
    try testing.expectEqual(@as(u32, 32), Vi.lineInstructions(32));
    try testing.expectEqual(@as(u32, 32), Vi.lineInstructions(0));
    try testing.expectEqual(@as(u32, 46_872_000), Vi.instructionsPerSecond(525));
    try testing.expectEqual(@as(u32, 46_500_000), Vi.instructionsPerSecond(625));
    try testing.expectEqual(@as(u32, 0), Vi.instructionsPerSecond(32));
}

test "a vertical scale below one repeats framebuffer lines" {
    const std = @import("std");
    const testing = std.testing;
    var rdram: [32]u8 = @splat(0);
    // Two source lines, two pixels, red then green.
    std.mem.writeInt(u16, rdram[0..2], 0xF801, .big);
    std.mem.writeInt(u16, rdram[2..4], 0xF801, .big);
    std.mem.writeInt(u16, rdram[4..6], 0x07C1, .big);
    std.mem.writeInt(u16, rdram[6..8], 0x07C1, .big);
    // vrange span 8 is four output lines.
    var vi = Vi{ .control = 2, .origin = 0, .width = 2, .vrange = 8, .vscale = 0x200 };
    var out: [8]Rgba = undefined;
    try testing.expectEqual(@as(u32, 8), try vi.present(&rdram, &out));
    try testing.expectEqual(@as(u8, 255), out[0].r);
    try testing.expectEqual(@as(u8, 255), out[2].r);
    try testing.expectEqual(@as(u8, 0), out[0].g);
    // Output line 2 samples source line 1 when the scale is one half.
    try testing.expectEqual(@as(u8, 255), out[2 * 2].g);
    try testing.expectEqual(@as(u8, 255), out[3 * 2].g);
    try testing.expectEqual(@as(u8, 0), out[2 * 2].r);
}

test "an empty horizontal range on a full field shows black" {
    const testing = @import("std").testing;
    const rdram: [32]u8 = @splat(0xFF);
    var vi = Vi{ .control = 2, .width = 2, .vsync = 525, .hrange = 0x006C02EC, .vrange = 8, .vscale = 0x400 };
    var out: [8]Rgba = undefined;
    try testing.expectEqual(@as(u32, 8), try vi.present(&rdram, &out));
    try testing.expectEqual(@as(u8, 255), out[0].r);
    vi.hrange = 0;
    try testing.expectEqual(@as(u32, 8), try vi.present(&rdram, &out));
    for (out) |pixel| try testing.expectEqual(Rgba{ .r = 0, .g = 0, .b = 0, .a = 255 }, pixel);
}

test "a red 16-bit pixel expands by repeating its top bits" {
    const pixel = rgba16(0xF800);
    try @import("std").testing.expectEqual(@as(u8, 255), pixel.r);
    try @import("std").testing.expectEqual(@as(u8, 0), pixel.g);
    try @import("std").testing.expectEqual(@as(u8, 0), pixel.b);
    try @import("std").testing.expectEqual(@as(u8, 0), pixel.a);
    const green = rgba16(0x07C0);
    try @import("std").testing.expectEqual(@as(u8, 255), green.g);
}

test "a partly covered pixel mixes with its surroundings unless the filter is off" {
    const std = @import("std");
    const testing = std.testing;
    // Three lines of five white pixels, with a black one in the middle covered by one eighth.
    var rdram: [30]u8 = @splat(0xFF);
    std.mem.writeInt(u16, rdram[14..16], 0x0001, .big);
    var coverage: [15]u8 = @splat(coverage_mod.whole);
    coverage[7] = coverage_mod.pack(0x0001, 1);
    var vi = Vi{ .control = 2, .width = 5, .vrange = 6, .vscale = 0x400 };
    var out: [15]Rgba = undefined;
    _ = try vi.presentSmooth(&rdram, &coverage, &out);
    try testing.expectEqual(@as(u8, 223), out[7].r);
    try testing.expectEqual(@as(u8, 255), out[6].r);
    // The divot filter removes what is left of a lone pixel.
    vi.control = 2 | 1 << 4;
    _ = try vi.presentSmooth(&rdram, &coverage, &out);
    try testing.expectEqual(@as(u8, 255), out[7].r);
    vi.control = 2 | 2 << 8;
    _ = try vi.presentSmooth(&rdram, &coverage, &out);
    try testing.expectEqual(@as(u8, 0), out[7].r);
    // The processor wrote the pixel since, so the coverage no longer applies.
    vi.control = 2;
    std.mem.writeInt(u16, rdram[14..16], 0x0801, .big);
    _ = try vi.presentSmooth(&rdram, &coverage, &out);
    try testing.expectEqual(@as(u8, 8), out[7].r);
}
