const std = @import("std");

pub const default_limit: usize = 64 * 1024 * 1024;

pub const Order = enum { big, pair, word };

pub const Header = struct {
    bus: u32,
    clock: u32,
    entry: u32,
    sdk: u32,
    check: u64,
    title: [20]u8,
    code: [4]u8,
    version: u8,
};

pub const Image = struct {
    bytes: []u8,
    order: Order,
    header: Header,

    pub fn deinit(self: *Image, allocator: std.mem.Allocator) void {
        allocator.free(self.bytes);
        self.bytes = &.{};
    }
};

pub const RestoreError = error{
    TooShort,
    Misaligned,
    TooLarge,
    OutOfMemory,
};

const pair_magic: u32 = 0x37804012;
const word_magic: u32 = 0x40123780;

pub fn restore(allocator: std.mem.Allocator, input: []const u8, limit: usize) RestoreError!Image {
    const order = detect(input);
    switch (order) {
        .pair => if (input.len % 2 != 0) return error.Misaligned,
        .word => if (input.len % 4 != 0) return error.Misaligned,
        .big => {},
    }
    if (input.len > limit) return error.TooLarge;
    if (input.len < 64) return error.TooShort;

    const bytes = try allocator.alloc(u8, input.len);
    @memcpy(bytes, input);
    switch (order) {
        .big => {},
        .pair => swapPairs(bytes),
        .word => swapWords(bytes),
    }
    return .{
        .bytes = bytes,
        .order = order,
        .header = decode(bytes),
    };
}

pub fn formatReport(allocator: std.mem.Allocator, image: Image) error{OutOfMemory}![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.print(allocator, "bus: 0x{X:0>8}\n", .{image.header.bus});
    try out.print(allocator, "clock: 0x{X:0>8}\n", .{image.header.clock});
    try out.print(allocator, "entry: 0x{X:0>8}\n", .{image.header.entry});
    try out.print(allocator, "sdk: 0x{X:0>8}\n", .{image.header.sdk});
    try out.print(allocator, "check: 0x{X:0>16}\n", .{image.header.check});
    try out.appendSlice(allocator, "title: ");
    try writeEscaped(allocator, &out, &image.header.title);
    try out.appendSlice(allocator, "\ncode: ");
    try writeEscaped(allocator, &out, &image.header.code);
    try out.print(allocator, "\nversion: 0x{X:0>2}\n", .{image.header.version});
    try out.print(allocator, "order: {s}\n", .{@tagName(image.order)});
    try out.print(allocator, "bytes: {d}\n", .{image.bytes.len});
    return out.toOwnedSlice(allocator);
}

fn detect(input: []const u8) Order {
    if (input.len < 4) return .big;
    const first = std.mem.readInt(u32, input[0..4], .big);
    if (first == pair_magic) return .pair;
    if (first == word_magic) return .word;
    return .big;
}

fn decode(bytes: []const u8) Header {
    var header: Header = undefined;
    header.bus = std.mem.readInt(u32, bytes[0..4], .big);
    header.clock = std.mem.readInt(u32, bytes[4..8], .big);
    header.entry = std.mem.readInt(u32, bytes[8..12], .big);
    header.sdk = std.mem.readInt(u32, bytes[12..16], .big);
    header.check = std.mem.readInt(u64, bytes[16..24], .big);
    @memcpy(&header.title, bytes[0x20..0x34]);
    @memcpy(&header.code, bytes[0x3B..0x3F]);
    header.version = bytes[0x3F];
    return header;
}

fn swapPairs(bytes: []u8) void {
    var i: usize = 0;
    while (i + 1 < bytes.len) : (i += 2) {
        std.mem.swap(u8, &bytes[i], &bytes[i + 1]);
    }
}

fn swapWords(bytes: []u8) void {
    var i: usize = 0;
    while (i + 3 < bytes.len) : (i += 4) {
        std.mem.swap(u8, &bytes[i], &bytes[i + 3]);
        std.mem.swap(u8, &bytes[i + 1], &bytes[i + 2]);
    }
}

fn writeEscaped(allocator: std.mem.Allocator, out: *std.ArrayList(u8), bytes: []const u8) !void {
    for (bytes) |byte| {
        if (byte >= 0x20 and byte <= 0x7E) {
            try out.append(allocator, byte);
        } else {
            try out.print(allocator, "\\x{X:0>2}", .{byte});
        }
    }
}

fn fixtureBig() [64]u8 {
    var bytes: [64]u8 = @splat(0);
    std.mem.writeInt(u32, bytes[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, bytes[4..8], 0x0000000F, .big);
    std.mem.writeInt(u32, bytes[8..12], 0x80000400, .big);
    @memcpy(bytes[0x20..0x28], "HOMEBREW");
    @memset(bytes[0x28..0x34], ' ');
    @memcpy(bytes[0x3B..0x3F], "NEDE");
    return bytes;
}

fn swapped(order: Order, source: [64]u8) [64]u8 {
    var bytes = source;
    switch (order) {
        .big => {},
        .pair => swapPairs(&bytes),
        .word => swapWords(&bytes),
    }
    return bytes;
}

fn expectHeader(header: Header) !void {
    try std.testing.expectEqual(@as(u32, 0x80371240), header.bus);
    try std.testing.expectEqual(@as(u32, 0x0000000F), header.clock);
    try std.testing.expectEqual(@as(u32, 0x80000400), header.entry);
    try std.testing.expectEqual(@as(u32, 0), header.sdk);
    try std.testing.expectEqual(@as(u64, 0), header.check);
    try std.testing.expectEqualStrings("HOMEBREW" ++ "            ", &header.title);
    try std.testing.expectEqualStrings("NEDE", &header.code);
    try std.testing.expectEqual(@as(u8, 0), header.version);
}

test "three layouts restore one header" {
    const allocator = std.testing.allocator;
    const big = fixtureBig();
    const layouts = [_]Order{ .big, .pair, .word };
    for (layouts) |order| {
        const raw = swapped(order, big);
        var image = try restore(allocator, &raw, default_limit);
        defer image.deinit(allocator);
        try std.testing.expectEqual(order, image.order);
        try std.testing.expectEqual(@as(usize, 64), image.bytes.len);
        try std.testing.expectEqualSlices(u8, &big, image.bytes);
        try expectHeader(image.header);

        const report = try formatReport(allocator, image);
        defer allocator.free(report);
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
            \\order: {s}
            \\bytes: 64
            \\
        , .{ "HOMEBREW" ++ "            ", @tagName(order) });
        try std.testing.expectEqualStrings(expected, report);
    }
}

test "short, misaligned, and over-limit images have no header" {
    const allocator = std.testing.allocator;
    const big = fixtureBig();
    const short = big[0..63];
    try std.testing.expectError(error.TooShort, restore(allocator, short, default_limit));

    var odd: [65]u8 = @splat(0);
    const pair = swapped(.pair, big);
    @memcpy(odd[0..64], &pair);
    try std.testing.expectError(error.Misaligned, restore(allocator, &odd, default_limit));

    var unaligned: [66]u8 = @splat(0);
    const word = swapped(.word, big);
    @memcpy(unaligned[0..64], &word);
    try std.testing.expectError(error.Misaligned, restore(allocator, &unaligned, default_limit));

    try std.testing.expectError(error.TooLarge, restore(allocator, &big, 32));
}

test "an unknown first word stays big-endian" {
    const allocator = std.testing.allocator;
    var bytes = fixtureBig();
    bytes[0] = 0x81;
    var image = try restore(allocator, &bytes, default_limit);
    defer image.deinit(allocator);
    try std.testing.expectEqual(Order.big, image.order);
    try std.testing.expectEqual(@as(usize, 20), image.header.title.len);
    try std.testing.expectEqualStrings("HOMEBREW" ++ "            ", &image.header.title);
    try std.testing.expectEqual(@as(u32, 0x81371240), image.header.bus);
}

test "a non-printable title byte is escaped" {
    const allocator = std.testing.allocator;
    var bytes = fixtureBig();
    bytes[0x20] = 0x01;
    var image = try restore(allocator, &bytes, default_limit);
    defer image.deinit(allocator);
    const report = try formatReport(allocator, image);
    defer allocator.free(report);
    try std.testing.expect(std.mem.indexOf(u8, report, "title: \\x01OMEBREW") != null);
}
