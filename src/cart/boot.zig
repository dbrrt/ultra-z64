//! High-level cold boot. The caller names the chip. No boot ROM is read.

const std = @import("std");
const machine_mod = @import("../machine/machine.zig");
const Machine = machine_mod.Machine;

pub const Video = enum { pal, ntsc, mpal };

pub const Error = error{ ShortImage, UnknownIdentity };

/// CIC, video, and RDRAM size taken from the cartridge header and IPL3 CRC.
pub const Guess = struct {
    identity: u32,
    video: Video,
    memory: u32,
};

/// A known IPL3 selects that CIC and 8 MiB. An unknown IPL3 stays homebrew on 4 MiB.
/// Country `P` and the other PAL letters select PAL; everything else is NTSC.
pub fn guess(image: []const u8) Guess {
    if (image.len < 0x1000) {
        return .{ .identity = 0, .video = .ntsc, .memory = machine_mod.rdram_4mib };
    }
    const identity = identityFromCrc(std.hash.Crc32.hash(image[0x40..0x1000]));
    const video = videoFromCountry(image[0x3E]);
    const memory: u32 = if (identity == 0) machine_mod.rdram_4mib else machine_mod.rdram_8mib;
    return .{ .identity = identity, .video = video, .memory = memory };
}

fn identityFromCrc(crc: u32) u32 {
    return switch (crc) {
        0x6170A4A1 => 6101,
        0x90BB6CB5 => 6102,
        0x0B050EE0 => 6103,
        0x98BC2C86 => 6105,
        0xACC8580A => 6106,
        else => 0,
    };
}

fn videoFromCountry(country: u8) Video {
    return switch (country) {
        'P', 'U', 'D', 'F', 'I', 'S', 'H', 'X', 'Y', 'W' => .pal,
        else => .ntsc,
    };
}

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
    m.rsp.r[4] = 0;
    m.rsp.r[5] = 0;
    m.rsp.r[6] = 0;
    m.rsp.r[11] = 0;
    m.cpu.pc = pc;
    m.cpu.r[29] = 0xFFFFFFFFA4001FF0;
    m.cpu.r[20] = videoWord(video);
    m.cpu.r[22] = seed(kind);
    m.cpu.cop0.status = 0x34000000;
    m.cpu.cop0.config = 0x7006E463;
    // IPL3 X105 leaves these RSP registers for OoT's rspboot check. A high-level boot skips IPL3, and a failed check clears signal 7 so later tasks corrupt RDRAM.
    if (kind == .cic6105) {
        m.rsp.r[4] = 0x03A04820;
        m.rsp.r[5] = 0x0004E000;
        m.rsp.r[6] = 0x25290004;
        m.rsp.r[11] = 0x000003D8;
    }
    // CIC 6103 copies IPL3 from DMEM 0x4C0 to RDRAM 0. Excitebike reads the word at 0x284 and, if it is missing, parks the Z buffer on top of live code.
    if (kind == .cic6103 and image.len >= 0x768 and m.rdram.len >= 0x2A8) {
        @memcpy(m.rdram[0..0x2A8], image[0x4C0..0x768]);
    }
    // The last step of that IPL3 fills both RSP memories with ones and leaves its chip number in the first instruction word.
    // Excitebike checks both words. When one is missing it adds a delay loop to every picture and lengthens it each time.
    if (kind == .cic6103) {
        @memset(&m.rsp.dmem, 0xFF);
        @memset(&m.rsp.imem, 0xFF);
        std.mem.writeInt(u32, m.rsp.imem[0..4], chipWord(kind), .big);
    }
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

test "guess reads the IPL3 CRC and the country byte" {
    var image: [0x1000]u8 = @splat(0);
    image[0x3E] = 'P';
    const blank = guess(&image);
    try std.testing.expectEqual(@as(u32, 0), blank.identity);
    try std.testing.expect(blank.video == .pal);
    try std.testing.expectEqual(@as(u32, machine_mod.rdram_4mib), blank.memory);

    try std.testing.expectEqual(@as(u32, 6101), identityFromCrc(0x6170A4A1));
    try std.testing.expectEqual(@as(u32, 6102), identityFromCrc(0x90BB6CB5));
    try std.testing.expectEqual(@as(u32, 6103), identityFromCrc(0x0B050EE0));
    try std.testing.expectEqual(@as(u32, 6105), identityFromCrc(0x98BC2C86));
    try std.testing.expectEqual(@as(u32, 6106), identityFromCrc(0xACC8580A));
    try std.testing.expectEqual(@as(u32, 0), identityFromCrc(0xDEADBEEF));
    try std.testing.expect(videoFromCountry('E') == .ntsc);
    try std.testing.expect(videoFromCountry('P') == .pal);
}

test "6103 leaves ones in the RSP memories and its number in the first instruction word" {
    const allocator = std.testing.allocator;
    var image: [0x1008]u8 = @splat(0);
    std.mem.writeInt(u32, image[8..12], 0x80125C00, .big);
    var m = try Machine.init(allocator, &image, machine_mod.rdram_4mib);
    defer m.deinit();
    try boot(&m, &image, 6103, .pal);
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), std.mem.readInt(u32, m.rsp.dmem[0..4], .big));
    try std.testing.expectEqual(@as(u32, 6103), std.mem.readInt(u32, m.rsp.imem[0..4], .big));
    try std.testing.expectEqual(@as(u8, 0xFF), m.rsp.imem[4]);
    try std.testing.expectEqual(@as(u8, 0xFF), m.rsp.imem[0xFFF]);

    var other = try Machine.init(allocator, &image, machine_mod.rdram_4mib);
    defer other.deinit();
    try boot(&other, &image, 6102, .ntsc);
    try std.testing.expectEqual(@as(u8, 0), other.rsp.dmem[0]);
    try std.testing.expectEqual(@as(u8, 0), other.rsp.imem[0]);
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
    image[0x744] = 0x24;
    image[0x745] = 0x0B;
    image[0x746] = 0x17;
    image[0x747] = 0xD7;
    try boot(&m, &image, 6103, .pal);
    try std.testing.expectEqual(@as(u32, 0x240B17D7), std.mem.readInt(u32, m.rdram[0x284..][0..4], .big));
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
    try std.testing.expectEqual(@as(u32, 0x03A04820), m.rsp.r[4]);
    try std.testing.expectEqual(@as(u32, 0x0004E000), m.rsp.r[5]);
    try std.testing.expectEqual(@as(u32, 0x25290004), m.rsp.r[6]);
    try std.testing.expectEqual(@as(u32, 0x000003D8), m.rsp.r[11]);
    try boot(&m, &image, 6102, .ntsc);
    try std.testing.expectEqual(@as(u32, 0), m.rsp.r[4]);
    try std.testing.expectEqual(@as(u32, 0), m.rsp.r[11]);
}
