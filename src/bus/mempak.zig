//! Controller Pak: 32 KiB of SRAM behind a controller accessory port.

const std = @import("std");

pub const len: usize = 32768;
pub const page_len: usize = 256;
pub const block_len: usize = 32;

/// A freshly formatted pak. The same bytes every time, so a run stays deterministic.
pub const formatted: [len]u8 = makeFormatted();

pub fn addressCrc(addr: u16) u5 {
    const table = [_]u8{ 0x01, 0x1A, 0x0D, 0x1C, 0x0E, 0x07, 0x19, 0x16, 0x0B, 0x1F, 0x15 };
    var crc: u8 = 0;
    var bit: u4 = 0;
    while (bit < 11) : (bit += 1) {
        if (addr & (@as(u16, 0x8000) >> bit) != 0) crc ^= table[bit];
    }
    return @truncate(crc);
}

pub fn dataCrc(data: []const u8) u8 {
    var crc: u8 = 0;
    for (data) |byte| {
        crc ^= byte;
        var bit: u8 = 0;
        while (bit < 8) : (bit += 1) {
            crc = if (crc & 0x80 != 0) (crc << 1) ^ 0x85 else crc << 1;
        }
    }
    return crc;
}

pub fn readBlock(pak: *const [len]u8, addr_word: u16, out: *[block_len]u8) bool {
    const addr = addr_word & 0xFFE0;
    if (addressCrc(addr) != @as(u5, @truncate(addr_word))) return false;
    if (addr < 0x8000) {
        @memcpy(out, pak[addr..][0..block_len]);
    } else {
        @memset(out, 0);
    }
    return true;
}

pub fn writeBlock(pak: *[len]u8, addr_word: u16, data: *const [block_len]u8) bool {
    const addr = addr_word & 0xFFE0;
    if (addressCrc(addr) != @as(u5, @truncate(addr_word))) return false;
    if (addr < 0x8000) @memcpy(pak[addr..][0..block_len], data);
    return true;
}

fn makeFormatted() [len]u8 {
    @setEvalBranchQuota(20000);
    var pak: [len]u8 = @splat(0);
    var label: u8 = 0;
    while (label < 32) : (label += 1) pak[label] = label;
    pak[0] = 0x81;

    var block: [block_len]u8 = @splat(0);
    const serial = [_]u8{
        0x55, 0x4C, 0x54, 0x52, 0x41, 0x36, 0x34, 0x50,
        0x41, 0x4B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
    };
    @memcpy(block[0..24], &serial);
    block[0x19] = 0x01;
    block[0x1A] = 0x01;
    sealId(&block);
    const spots = [_]usize{ 0x20, 0x60, 0x80, 0xC0 };
    for (spots) |at| @memcpy(pak[at..][0..block_len], &block);

    writeFat(pak[page_len .. page_len * 2]);
    @memcpy(pak[page_len * 2 .. page_len * 3], pak[page_len .. page_len * 2]);
    return pak;
}

fn sealId(block: *[block_len]u8) void {
    var sum: u16 = 0;
    var at: usize = 0;
    while (at < 0x1C) : (at += 2) {
        sum +%= (@as(u16, block[at]) << 8) | block[at + 1];
    }
    block[0x1C] = @truncate(sum >> 8);
    block[0x1D] = @truncate(sum);
    const inverted = 0xFFF2 -% sum;
    block[0x1E] = @truncate(inverted >> 8);
    block[0x1F] = @truncate(inverted);
}

fn writeFat(page: []u8) void {
    @memset(page, 0);
    var page_no: usize = 5;
    while (page_no < 128) : (page_no += 1) {
        page[page_no * 2 + 1] = 3;
    }
    var sum: u8 = 0;
    for (page[2..]) |byte| sum +%= byte;
    page[1] = sum;
}

fn idSum(block: []const u8) u16 {
    var sum: u16 = 0;
    var at: usize = 0;
    while (at < 0x1C) : (at += 2) {
        sum +%= (@as(u16, block[at]) << 8) | block[at + 1];
    }
    return sum;
}

test "a formatted pak has a valid id, a free-page FAT, and 123 free pages" {
    const pak = formatted;
    try std.testing.expectEqual(@as(u8, 0x81), pak[0]);
    const block = pak[0x20..0x40];
    try std.testing.expectEqual(@as(u8, 0x01), block[0x19]);
    try std.testing.expectEqual(@as(u8, 0x01), block[0x1A]);
    const sum = idSum(block);
    try std.testing.expectEqual(sum, (@as(u16, block[0x1C]) << 8) | block[0x1D]);
    try std.testing.expectEqual(@as(u16, 0xFFF2), sum +% ((@as(u16, block[0x1E]) << 8) | block[0x1F]));
    try std.testing.expectEqualSlices(u8, block, pak[0x60..0x80]);
    try std.testing.expectEqualSlices(u8, pak[page_len .. page_len * 2], pak[page_len * 2 .. page_len * 3]);

    var free: usize = 0;
    var page_no: usize = 5;
    while (page_no < 128) : (page_no += 1) {
        const entry = (@as(u16, pak[page_len + page_no * 2]) << 8) | pak[page_len + page_no * 2 + 1];
        if (entry == 3) free += 1;
    }
    try std.testing.expectEqual(@as(usize, 123), free);

    var fat_sum: u8 = 0;
    for (pak[page_len + 2 .. page_len * 2]) |byte| fat_sum +%= byte;
    try std.testing.expectEqual(fat_sum, pak[page_len + 1]);
}

test "accessory address and data CRCs match the joybus tables" {
    try std.testing.expectEqual(@as(u5, 0), addressCrc(0));
    try std.testing.expectEqual(@as(u5, 0x15), addressCrc(0x0020));
    try std.testing.expectEqual(@as(u5, 0x01), addressCrc(0x8000));
    const zeros: [block_len]u8 = @splat(0);
    try std.testing.expectEqual(@as(u8, 0), dataCrc(&zeros));
    var sample: [block_len]u8 = @splat(0);
    sample[0] = 0x81;
    try std.testing.expect(dataCrc(&sample) != 0);
}

test "a pak block writes and reads back, and a bad address CRC is refused" {
    var pak = formatted;
    const addr: u16 = 0x0500 | @as(u16, addressCrc(0x0500));
    var written: [block_len]u8 = @splat(0x5A);
    try std.testing.expect(writeBlock(&pak, addr, &written));
    var read: [block_len]u8 = @splat(0);
    try std.testing.expect(readBlock(&pak, addr, &read));
    try std.testing.expectEqualSlices(u8, &written, &read);

    try std.testing.expect(!readBlock(&pak, 0x0500, &read));
    var bank: [block_len]u8 = undefined;
    const bank_addr: u16 = 0x8000 | @as(u16, addressCrc(0x8000));
    try std.testing.expect(readBlock(&pak, bank_addr, &bank));
    const zeros: [block_len]u8 = @splat(0);
    try std.testing.expectEqualSlices(u8, &zeros, &bank);
}
