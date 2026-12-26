//! Cartridge save. The caller owns the bytes. An unknown kind writes nothing.

const std = @import("std");

pub const header_at: usize = 0x18;
pub const eeprom_len: usize = 512;
pub const eeprom16_len: usize = 2048;
pub const sram_len: usize = 32768;
pub const flash_len: usize = 131072;
pub const sram_base: u32 = 0x08000000;
pub const flash_base: u32 = 0x08000000;
pub const flash_cmd: u32 = 0x08010000;
pub const flash_sector: usize = 128 * 128;
pub const status_word: u32 = 0x11118001;
/// What a DMA reads outside read mode: the chip type, then a maker whose pages are addressed by byte.
pub const flash_id = [8]u8{ 0x11, 0x11, 0x80, 0x01, 0x00, 0xC2, 0x00, 0x1D };

pub const Kind = enum { none, eeprom, sram, flash, eeprom16 };

pub const Load = union(enum) { miss, value: u64, unmapped };
pub const Store = enum { miss, ok, unmapped };

pub fn headerByte(cart: []const u8) u8 {
    if (cart.len <= header_at) return 0;
    return cart[header_at];
}

pub fn resolve(kind: u8) error{UnknownKind}!Kind {
    return switch (kind) {
        0 => .none,
        1 => .eeprom,
        2 => .sram,
        3 => .flash,
        else => error.UnknownKind,
    };
}

/// Save kind from the header byte, or a known commercial cart code when the header is blank.
pub fn guess(cart: []const u8) Kind {
    const from_header = headerByte(cart);
    if (from_header != 0) return resolve(from_header) catch .none;
    if (cart.len < 0x3F) return .none;
    const code = cart[0x3B..][0..4];
    // Retail carts leave header byte 0x18 unused; map known codes.
    // Paper Mario and Majora's Mask — FlashRAM.
    if (std.mem.eql(u8, code, "NMQE") or std.mem.eql(u8, code, "NMQP") or std.mem.eql(u8, code, "NMQJ")) return .flash;
    if (std.mem.eql(u8, code, "NZSE") or std.mem.eql(u8, code, "NZSP") or std.mem.eql(u8, code, "NZSJ")) return .flash;
    // Ocarina of Time — 32 KiB SRAM. Without it, SI still answers EEPROM for kind.none
    // (SM64 home path) and OoT takes the wrong save path then softlocks after the N.
    if (std.mem.eql(u8, code, "NZLE") or std.mem.eql(u8, code, "NZLP") or std.mem.eql(u8, code, "NZLJ") or
        std.mem.eql(u8, code, "CZLE") or std.mem.eql(u8, code, "CZLP") or std.mem.eql(u8, code, "CZLJ")) return .sram;
    // Excitebike 64 — 16 Kbit EEPROM. A 4 Kbit identify leaves the game in the post-logo hang.
    if (std.mem.eql(u8, code, "NMXE") or std.mem.eql(u8, code, "NMXP") or std.mem.eql(u8, code, "NMXJ")) return .eeprom16;
    // Super Smash Bros. — 32 KiB SRAM.
    if (std.mem.eql(u8, code, "NALE") or std.mem.eql(u8, code, "NALP") or std.mem.eql(u8, code, "NALJ")) return .sram;
    return .none;
}

pub fn kindByte(kind: Kind) u8 {
    return switch (kind) {
        .none => 0,
        .eeprom, .eeprom16 => 1,
        .sram => 2,
        .flash => 3,
    };
}

pub fn sizeOf(kind: Kind) usize {
    return switch (kind) {
        .none => 0,
        .eeprom => eeprom_len,
        .eeprom16 => eeprom16_len,
        .sram => sram_len,
        .flash => flash_len,
    };
}

pub const Save = struct {
    kind: Kind = .none,
    bytes: []u8 = &.{},
    mode: Mode = .read,
    erase: Erase = .none,
    /// The low byte tells the game that the last program (4) or erase (8) worked.
    flash_status: u32 = status_word,
    buffer: [128]u8 = @splat(0),
    /// Blank 4K EEPROM used when the caller did not lend one. Reads answer 0xFF until a write.
    scratch: [512]u8 = @splat(0xFF),

    pub const Mode = enum { read, status };
    pub const Erase = union(enum) { none, chip, sector: u16 };

    pub fn load(self: *const Save, physical: u32, width: u32) Load {
        return switch (self.kind) {
            .none, .eeprom, .eeprom16 => .miss,
            .sram => self.loadBytes(physical, width, sram_base, sram_len),
            .flash => self.loadFlash(physical, width),
        };
    }

    pub fn store(self: *Save, physical: u32, width: u32, value: u64) Store {
        return switch (self.kind) {
            .none, .eeprom, .eeprom16 => .miss,
            .sram => self.storeSram(physical, width, value),
            .flash => self.storeFlash(physical, width, value),
        };
    }

    pub fn eepromCommand(self: *Save, ram: *[64]u8, index: usize) void {
        if (index + 1 >= ram.len) return;
        const held: []u8 = if (self.kind == .eeprom and self.bytes.len == eeprom_len)
            self.bytes
        else if (self.kind == .eeprom16 and self.bytes.len == eeprom16_len)
            self.bytes
        else if (self.kind == .none)
            &self.scratch
        else {
            ram[index + 1] |= 0x40;
            return;
        };
        const blocks = held.len / 8;
        const send: usize = ram[index];
        const receive: usize = ram[index + 1];
        const command_at = index + 2;
        if (command_at >= ram.len) {
            ram[index + 1] |= 0x40;
            return;
        }
        const response_at = command_at + send;
        switch (ram[command_at]) {
            0x04 => {
                if (send != 2 or receive != 8 or command_at + 1 >= ram.len or response_at + 8 > ram.len) {
                    ram[index + 1] |= 0x40;
                    return;
                }
                const block: usize = ram[command_at + 1];
                if (block >= blocks) {
                    ram[index + 1] |= 0x40;
                    return;
                }
                const at = block * 8;
                @memcpy(ram[response_at..][0..8], held[at..][0..8]);
            },
            0x05 => {
                if (send != 10 or receive != 1 or command_at + 9 >= ram.len or response_at >= ram.len) {
                    ram[index + 1] |= 0x40;
                    return;
                }
                const block: usize = ram[command_at + 1];
                if (block >= blocks) {
                    ram[index + 1] |= 0x40;
                    return;
                }
                const at = block * 8;
                @memcpy(held[at..][0..8], ram[command_at + 2 ..][0..8]);
                ram[response_at] = 0;
            },
            else => ram[index + 1] |= 0x40,
        }
    }

    fn loadFlash(self: *const Save, physical: u32, width: u32) Load {
        switch (spanOf(physical, width, flash_base, flash_len)) {
            .miss => return .miss,
            .unmapped => return .unmapped,
            .offset => |off| {
                if (self.mode == .status) {
                    if (physical != flash_base) return .{ .value = 0 };
                    return .{ .value = statusPrefix(self.flash_status, width) };
                }
                if (off + width > self.bytes.len) return .unmapped;
                return .{ .value = readBe(self.bytes[off..][0..width]) };
            },
        }
    }

    fn loadBytes(self: *const Save, physical: u32, width: u32, base: u32, len: usize) Load {
        switch (spanOf(physical, width, base, len)) {
            .miss => return .miss,
            .unmapped => return .unmapped,
            .offset => |off| {
                if (off + width > self.bytes.len) return .unmapped;
                return .{ .value = readBe(self.bytes[off..][0..width]) };
            },
        }
    }

    fn storeSram(self: *Save, physical: u32, width: u32, value: u64) Store {
        switch (spanOf(physical, width, sram_base, sram_len)) {
            .miss => return .miss,
            .unmapped => return .unmapped,
            .offset => |off| {
                if (off + width > self.bytes.len) return .unmapped;
                writeBe(self.bytes[off..][0..width], value);
                return .ok;
            },
        }
    }

    fn storeFlash(self: *Save, physical: u32, width: u32, value: u64) Store {
        if (width == 4 and physical == flash_cmd) {
            self.command(@truncate(value));
            return .ok;
        }
        switch (spanOf(physical, width, flash_base, flash_len)) {
            .miss => return .miss,
            .unmapped => return .unmapped,
            .offset => {
                self.poke(physical, width, value);
                return .ok;
            },
        }
    }

    fn command(self: *Save, value: u32) void {
        switch (value & 0xFF000000) {
            0xF0000000 => self.mode = .read,
            0xE1000000, 0xD2000000 => self.mode = .status,
            0x4B000000 => self.erase = .{ .sector = @truncate(value) },
            0x3C000000 => self.erase = .chip,
            0x78000000 => self.eraseFlash(),
            // The page buffer fills next. The page command programs it.
            0xB4000000 => {},
            0xA5000000 => self.program(@truncate(value)),
            else => {},
        }
    }

    fn program(self: *Save, page: u16) void {
        self.mode = .status;
        self.flash_status = status_word & 0xFFFFFF00 | 0x04;
        const at = @as(usize, page) * 128;
        if (at + 128 > self.bytes.len) return;
        @memcpy(self.bytes[at..][0..128], &self.buffer);
    }

    fn eraseFlash(self: *Save) void {
        self.mode = .status;
        self.flash_status = status_word & 0xFFFFFF00 | 0x08;
        switch (self.erase) {
            .none => {},
            .chip => @memset(self.bytes, 0xFF),
            .sector => |page| {
                const at = @as(usize, page) * 128 / flash_sector * flash_sector;
                if (at + flash_sector <= self.bytes.len) @memset(self.bytes[at..][0..flash_sector], 0xFF);
            },
        }
        self.erase = .none;
    }

    fn poke(self: *Save, physical: u32, width: u32, value: u64) void {
        var tmp: [8]u8 = @splat(0);
        writeBe(tmp[0..width], value);
        var index: u32 = 0;
        while (index < width) : (index += 1) {
            self.buffer[(physical + index - flash_base) & 127] = tmp[index];
        }
    }
};

const Span = union(enum) { miss, unmapped, offset: usize };

fn spanOf(physical: u32, width: u32, base: u32, len: usize) Span {
    const end = @as(u64, base) + len;
    if (end > 0x100000000) return .miss;
    if (@as(u64, physical) < base or @as(u64, physical) >= end) return .miss;
    if (@as(u64, physical) + width > end) return .unmapped;
    return .{ .offset = physical - base };
}

fn statusPrefix(status: u32, width: u32) u64 {
    const word: u64 = status;
    return switch (width) {
        1 => word >> 24,
        2 => word >> 16,
        4 => word,
        8 => word << 32,
        else => 0,
    };
}

fn readBe(bytes: []const u8) u64 {
    return switch (bytes.len) {
        1 => bytes[0],
        2 => std.mem.readInt(u16, bytes[0..2], .big),
        4 => std.mem.readInt(u32, bytes[0..4], .big),
        8 => std.mem.readInt(u64, bytes[0..8], .big),
        else => unreachable,
    };
}

fn writeBe(bytes: []u8, value: u64) void {
    switch (bytes.len) {
        1 => bytes[0] = @truncate(value),
        2 => std.mem.writeInt(u16, bytes[0..2], @truncate(value), .big),
        4 => std.mem.writeInt(u32, bytes[0..4], @truncate(value), .big),
        8 => std.mem.writeInt(u64, bytes[0..8], value, .big),
        else => unreachable,
    }
}

test "guess reads Paper Mario as Flash and OoT as SRAM" {
    var cart: [0x40]u8 = @splat(0);
    @memcpy(cart[0x3B..][0..4], "NMQE");
    try std.testing.expectEqual(Kind.flash, guess(&cart));
    @memcpy(cart[0x3B..][0..4], "NZSP");
    try std.testing.expectEqual(Kind.flash, guess(&cart));
    @memcpy(cart[0x3B..][0..4], "NZLP");
    try std.testing.expectEqual(Kind.sram, guess(&cart));
    @memcpy(cart[0x3B..][0..4], "NMXP");
    try std.testing.expectEqual(Kind.eeprom16, guess(&cart));
    @memcpy(cart[0x3B..][0..4], "NALP");
    try std.testing.expectEqual(Kind.sram, guess(&cart));
    try std.testing.expectEqual(@as(usize, eeprom16_len), sizeOf(.eeprom16));
    cart[header_at] = 2;
    try std.testing.expectEqual(Kind.sram, guess(&cart));
    @memset(cart[0x3B..][0..4], 0);
    cart[header_at] = 0;
    try std.testing.expectEqual(Kind.none, guess(&cart));
}

test "an EEPROM block reads back and block 64 changes nothing" {
    var bytes: [eeprom_len]u8 = @splat(0x11);
    var save = Save{ .kind = .eeprom, .bytes = &bytes };
    var ram: [64]u8 = @splat(0);
    ram[0] = 10;
    ram[1] = 1;
    ram[2] = 0x05;
    ram[3] = 0;
    ram[4] = 0xA5;
    ram[13] = 0xFE;
    save.eepromCommand(&ram, 0);
    try std.testing.expectEqual(@as(u8, 0xA5), bytes[0]);
    try std.testing.expectEqual(@as(u8, 0), bytes[1]);
    try std.testing.expectEqual(@as(u8, 0x11), bytes[8]);
    try std.testing.expectEqual(@as(u8, 0), ram[12]);

    @memset(ram[0..], 0);
    ram[0] = 2;
    ram[1] = 8;
    ram[2] = 0x04;
    ram[3] = 0;
    save.eepromCommand(&ram, 0);
    try std.testing.expectEqual(@as(u8, 0xA5), ram[4]);
    try std.testing.expectEqual(@as(u8, 0), ram[5]);

    const before = bytes[0];
    @memset(ram[0..], 0);
    ram[0] = 10;
    ram[1] = 1;
    ram[2] = 0x05;
    ram[3] = 64;
    ram[4] = 0x5A;
    save.eepromCommand(&ram, 0);
    try std.testing.expect(ram[1] & 0x40 != 0);
    try std.testing.expectEqual(before, bytes[0]);
}

test "a 16K EEPROM block past 64 reads back" {
    var bytes: [eeprom16_len]u8 = @splat(0x11);
    var save = Save{ .kind = .eeprom16, .bytes = &bytes };
    var ram: [64]u8 = @splat(0);
    ram[0] = 10;
    ram[1] = 1;
    ram[2] = 0x05;
    ram[3] = 64;
    ram[4] = 0x5A;
    ram[13] = 0xFE;
    save.eepromCommand(&ram, 0);
    try std.testing.expectEqual(@as(u8, 0x5A), bytes[64 * 8]);
    try std.testing.expectEqual(@as(u8, 0), ram[12]);

    @memset(ram[0..], 0);
    ram[0] = 2;
    ram[1] = 8;
    ram[2] = 0x04;
    ram[3] = 64;
    save.eepromCommand(&ram, 0);
    try std.testing.expectEqual(@as(u8, 0x5A), ram[4]);
    try std.testing.expect(ram[1] & 0x40 == 0);
}

test "a Flash page program reads back and a page past the end copies nothing" {
    const bytes = try std.testing.allocator.alloc(u8, flash_len);
    defer std.testing.allocator.free(bytes);
    @memset(bytes, 0x11);
    bytes[flash_len - 1] = 0x22;
    var save = Save{ .kind = .flash, .bytes = bytes };
    try std.testing.expectEqual(Store.ok, save.store(flash_base, 1, 0xA5));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[0]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[0]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xB4000000));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[0]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xA5000000));
    try std.testing.expectEqual(@as(u8, 0xA5), bytes[0]);
    try std.testing.expectEqual(@as(u8, 0), bytes[1]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xF0000000));
    switch (save.load(flash_base, 1)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA5), value),
        else => return error.UnexpectedLoad,
    }
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xE1000000));
    switch (save.load(flash_base, 4)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x11118004), value),
        else => return error.UnexpectedLoad,
    }
    try std.testing.expectEqual(@as(u8, 0xA5), bytes[0]);

    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xB4000000));
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0xA5000400));
    try std.testing.expectEqual(@as(u8, 0x22), bytes[flash_len - 1]);
    try std.testing.expectEqual(@as(u8, 0xA5), bytes[0]);
}

test "a Flash erase clears one sector, and the whole chip on request" {
    const bytes = try std.testing.allocator.alloc(u8, flash_len);
    defer std.testing.allocator.free(bytes);
    @memset(bytes, 0x11);
    var save = Save{ .kind = .flash, .bytes = bytes };
    // Execute without a chosen sector erases nothing. Page 0x85 is in the second sector.
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0x78000000));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[0]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0x4B000085));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[flash_sector]);
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0x78000000));
    try std.testing.expectEqual(@as(u8, 0x11), bytes[flash_sector - 1]);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[flash_sector]);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[flash_sector * 2 - 1]);
    try std.testing.expectEqual(@as(u8, 0x11), bytes[flash_sector * 2]);
    try std.testing.expectEqual(Load{ .value = 0x11118008 }, save.load(flash_base, 4));

    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0x3C000000));
    try std.testing.expectEqual(Store.ok, save.store(flash_cmd, 4, 0x78000000));
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[0]);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[flash_len - 1]);
}
