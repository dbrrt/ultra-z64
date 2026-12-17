//! High-level cold boot. The caller names the chip. No boot ROM is read.

const std = @import("std");
const machine_mod = @import("../machine/machine.zig");
const Machine = machine_mod.Machine;

pub const Video = enum { pal, ntsc, mpal };

pub const Error = error{ ShortImage, UnknownIdentity };

pub fn boot(m: *Machine, image: []const u8, identity: u32, video: Video) Error!void {
    if (image.len < 0x1000) return error.ShortImage;
    const kind = try kindOf(identity);
    const entry = std.mem.readInt(u32, image[8..12], .big);
    const pc = adjusted(kind, entry);

    @memset(m.rdram, 0);
    const dest: u32 = @truncate(pc & 0x1FFFFFFF);
    if (image.len > 0x1000 and dest < m.size) {
        const source = image[0x1000..];
        const room = m.size - dest;
        const len = @min(source.len, room, @as(usize, 0x100000));
        @memcpy(m.rdram[dest..][0..len], source[0..len]);
    }
    const info = [_]u32{
        videoWord(video),
        0,
        0xB0000000,
        0,
        chipWord(kind),
        0,
        m.size,
    };
    for (info, 0..) |word, index| {
        const at = 0x300 + index * 4;
        std.mem.writeInt(u32, m.rdram[at..][0..4], word, .big);
    }

    m.cpu = .{};
    m.cpu.pc = pc;
    m.cpu.r[29] = 0xFFFFFFFFA4001FF0;
    m.cpu.r[20] = videoWord(video);
    m.cpu.r[22] = seed(kind);
    m.cpu.cop0.status = 0x34000000;
    m.cpu.cop0.config = 0x7006E463;
}

const Kind = enum { homebrew, cic6101, cic6102, cic6103, cic6105, cic6106, cic7102 };

fn kindOf(identity: u32) Error!Kind {
    return switch (identity) {
        0 => .homebrew,
        6101 => .cic6101,
        6102 => .cic6102,
        6103 => .cic6103,
        6105 => .cic6105,
        6106 => .cic6106,
        7102 => .cic7102,
        else => error.UnknownIdentity,
    };
}

fn adjusted(kind: Kind, entry: u32) u64 {
    return switch (kind) {
        .cic6103 => entry -% 0x100000,
        .cic6106 => entry -% 0x200000,
        .cic7102 => 0x80000480,
        else => entry,
    };
}

fn seed(kind: Kind) u64 {
    return switch (kind) {
        .cic6103 => 0x78,
        .cic6105 => 0x91,
        .cic6106 => 0x85,
        else => 0x3F,
    };
}

fn chipWord(kind: Kind) u32 {
    return switch (kind) {
        .homebrew => 0,
        .cic6101 => 6101,
        .cic6102 => 6102,
        .cic6103 => 6103,
        .cic6105 => 6105,
        .cic6106 => 6106,
        .cic7102 => 7102,
    };
}

fn videoWord(video: Video) u32 {
    return switch (video) {
        .pal => 0,
        .ntsc => 1,
        .mpal => 2,
    };
}

fn homebrewImage() [0x1008]u8 {
    var image: [0x1008]u8 = @splat(0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    const game = [_]u8{ 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 };
    @memcpy(image[0x1000..0x1008], &game);
    return image;
}

test "homebrew boot copies the game and writes the boot registers" {
    const image = homebrewImage();
    var m = try Machine.init(std.testing.allocator, &image, machine_mod.rdram_4mib);
    defer m.deinit();
    try boot(&m, &image, 0, .ntsc);
    try std.testing.expectEqual(@as(u64, 0x80000400), m.cpu.pc);
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0x02, 0x03, 0x04 }, m.rdram[0x400..0x404]);
    const info = [_]u32{ 1, 0, 0xB0000000, 0, 0, 0, 0x400000 };
    for (info, 0..) |word, index| {
        const at = 0x300 + index * 4;
        try std.testing.expectEqual(word, std.mem.readInt(u32, m.rdram[at..][0..4], .big));
    }
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFA4001FF0), m.cpu.r[29]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.r[19]);
    try std.testing.expectEqual(@as(u64, 1), m.cpu.r[20]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.r[21]);
    try std.testing.expectEqual(@as(u64, 0x3F), m.cpu.r[22]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.r[23]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.r[2]);
    try std.testing.expectEqual(@as(u64, 0x34000000), m.cpu.cop0.status);
    try std.testing.expectEqual(@as(u64, 0x7006E463), m.cpu.cop0.config);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.count);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.compare);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.cause);
}

test "6103 subtracts 0x100000 and a bad identity writes nothing" {
    var image: [0x1000]u8 = @splat(0);
    std.mem.writeInt(u32, image[8..12], 0x80125C00, .big);
    var m = try Machine.init(std.testing.allocator, &image, machine_mod.rdram_4mib);
    defer m.deinit();
    m.rdram[0] = 0xAA;
    try std.testing.expectError(error.UnknownIdentity, boot(&m, &image, 1, .ntsc));
    try std.testing.expectEqual(@as(u8, 0xAA), m.rdram[0]);
    try std.testing.expectError(error.ShortImage, boot(&m, image[0..0x40], 6103, .ntsc));
    try std.testing.expectEqual(@as(u8, 0xAA), m.rdram[0]);

    try boot(&m, &image, 6103, .pal);
    try std.testing.expectEqual(@as(u64, 0x80025C00), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x78), m.cpu.r[22]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.r[20]);
    try std.testing.expectEqual(@as(u32, 6103), std.mem.readInt(u32, m.rdram[0x310..][0..4], .big));

    try boot(&m, &image, 6106, .mpal);
    try std.testing.expectEqual(@as(u64, 0x7FF25C00), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x85), m.cpu.r[22]);
    try boot(&m, &image, 7102, .ntsc);
    try std.testing.expectEqual(@as(u64, 0x80000480), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x3F), m.cpu.r[22]);
    try boot(&m, &image, 6105, .ntsc);
    try std.testing.expectEqual(@as(u64, 0x80125C00), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x91), m.cpu.r[22]);
}
