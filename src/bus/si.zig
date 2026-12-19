//! SI DMA and the four controller ports. PIF ROM reads are zero.

const save_mod = @import("../cart/save.zig");
const mempak = @import("mempak.zig");

pub const Port = struct {
    present: bool = false,
    buttons: u16 = 0,
    x: i8 = 0,
    y: i8 = 0,
    /// Formatted Controller Pak. Reads and writes stay off until Info reports the insert.
    pak: [mempak.len]u8 = mempak.formatted,
    pak_present: bool = false,
    pak_seen: bool = false,
};

pub const Si = struct {
    dram: u32 = 0,
    status: u32 = 0,
    ram: [64]u8 = @splat(0),
    ports: [4]Port = .{
        .{ .present = true, .pak_present = true },
        .{},
        .{},
        .{},
    },

    pub fn readReg(self: *const Si, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.dram,
            0x18 => self.status,
            else => null,
        };
    }

    pub fn writeReg(self: *Si, offset: u32, value: u32, rdram: []u8, save: *save_mod.Save) bool {
        switch (offset) {
            0x00 => self.dram = value,
            0x04 => self.copy(rdram, false, save),
            0x10 => self.copy(rdram, true, save),
            // A write of any value clears the finish bit.
            0x18 => self.status &= ~@as(u32, 1 << 12),
            else => return false,
        }
        return true;
    }

    fn copy(self: *Si, rdram: []u8, into_pif: bool, save: *save_mod.Save) void {
        self.status &= ~@as(u32, 1);
        if (self.dram & 3 != 0 or @as(u64, self.dram) + 64 > rdram.len) return;
        if (into_pif) {
            @memcpy(self.ram[0..64], rdram[self.dram..][0..64]);
            runJoybus(&self.ram, &self.ports, save);
        } else {
            // PIF executes the configured frame on the SI read. Libultra's cached
            // Controller Pak path rewrites the address and leaves byte 63 clear.
            runJoybusFrame(&self.ram, &self.ports, save);
            // The game writes the button command once. Later frames only read this buffer back.
            refreshPads(&self.ram, &self.ports);
            @memcpy(rdram[self.dram..][0..64], self.ram[0..64]);
        }
        self.status |= 1 << 12;
    }
};

pub fn runJoybus(ram: *[64]u8, ports: *[4]Port, save: *save_mod.Save) void {
    if (ram[63] != 1) return;
    runJoybusFrame(ram, ports, save);
}

fn runJoybusFrame(ram: *[64]u8, ports: *[4]Port, save: *save_mod.Save) void {
    var index: usize = 0;
    var channel: usize = 0;
    while (index < 63) {
        const send = ram[index];
        if (send == 0) {
            channel += 1;
            index += 1;
            continue;
        }
        if (send == 0xFE) break;
        if (send == 0xFF) {
            index += 1;
            continue;
        }
        if (index + 1 >= 63) break;
        const receive = ram[index + 1];
        const command_at = index + 2;
        if (command_at + send > 63) break;
        const response_at = command_at + send;
        // Channel 4 is the cartridge EEPROM. Controllers are 0–3.
        if (channel == 4 and (save.kind == .eeprom or save.kind == .eeprom16 or save.kind == .none)) {
            if (send == 1 and receive >= 3 and response_at + 3 <= 64 and (ram[command_at] == 0 or ram[command_at] == 0xFF)) {
                ram[response_at] = 0x00;
                ram[response_at + 1] = if (save.kind == .eeprom16) 0xC0 else 0x80;
                ram[response_at + 2] = 0;
            } else if ((send == 2 or send == 10) and (ram[command_at] == 0x04 or ram[command_at] == 0x05)) {
                save.eepromCommand(ram, index);
            } else {
                ram[index + 1] |= 0x40;
            }
        } else if (channel >= ports.len or !ports[channel].present) {
            ram[index + 1] |= 0x80;
        } else if (send == 0) {
            ram[index + 1] |= 0x40;
        } else switch (ram[command_at]) {
            0x00, 0xFF => if (receive >= 3 and response_at + 3 <= 64) {
                ram[response_at] = 0x05;
                ram[response_at + 1] = 0;
                ram[response_at + 2] = pakStatus(&ports[channel]);
            },
            0x01 => if (receive >= 4 and response_at + 4 <= 64) {
                const port = ports[channel];
                ram[response_at] = @truncate(port.buttons >> 8);
                ram[response_at + 1] = @truncate(port.buttons);
                ram[response_at + 2] = @bitCast(port.x);
                ram[response_at + 3] = @bitCast(port.y);
            },
            0x02 => if (receive >= 1 and response_at + receive <= 64) {
                accessoryRead(&ports[channel], ram, command_at, send, response_at, receive);
            },
            0x03 => if (receive >= 1 and response_at < 64) {
                accessoryWrite(&ports[channel], ram, command_at, send, response_at);
            },
            else => ram[index + 1] |= 0x40,
        }
        channel += 1;
        index = response_at + receive;
    }
    ram[63] = 0;
}

fn pakStatus(port: *Port) u8 {
    if (!port.pak_present) return 0x02;
    if (!port.pak_seen) {
        port.pak_seen = true;
        return 0x03;
    }
    return 0x01;
}

fn accessoryAbsent(ram: *[64]u8, response_at: usize, receive: u8) void {
    const n: usize = receive;
    if (response_at + n > 64) return;
    @memset(ram[response_at..][0..n], 0);
    if (n >= 1) ram[response_at + n - 1] = 0xFF;
}

fn accessoryRead(port: *Port, ram: *[64]u8, command_at: usize, send: u8, response_at: usize, receive: u8) void {
    if (!port.pak_present or !port.pak_seen or send < 3 or receive < 33 or command_at + 2 >= 64) {
        accessoryAbsent(ram, response_at, receive);
        return;
    }
    const addr = (@as(u16, ram[command_at + 1]) << 8) | ram[command_at + 2];
    var block: [mempak.block_len]u8 = undefined;
    if (!mempak.readBlock(&port.pak, addr, &block)) {
        accessoryAbsent(ram, response_at, receive);
        return;
    }
    @memcpy(ram[response_at..][0..mempak.block_len], &block);
    ram[response_at + mempak.block_len] = mempak.dataCrc(&block);
}

fn accessoryWrite(port: *Port, ram: *[64]u8, command_at: usize, send: u8, response_at: usize) void {
    if (!port.pak_present or !port.pak_seen or send < 35 or command_at + 34 >= 64) {
        ram[response_at] = 0xFF;
        return;
    }
    const addr = (@as(u16, ram[command_at + 1]) << 8) | ram[command_at + 2];
    var block: [mempak.block_len]u8 = undefined;
    @memcpy(&block, ram[command_at + 3 ..][0..mempak.block_len]);
    if (!mempak.writeBlock(&port.pak, addr, &block)) {
        ram[response_at] = 0xFF;
        return;
    }
    ram[response_at] = mempak.dataCrc(&block);
}

/// Fill a controller read that is already sitting in the PIF. Later frames read this buffer without writing the command again.
fn refreshPads(ram: *[64]u8, ports: *const [4]Port) void {
    var index: usize = 0;
    var channel: usize = 0;
    while (index < 63) {
        const send = ram[index];
        if (send == 0 or send == 0xFF) {
            if (send == 0) channel += 1;
            index += 1;
            continue;
        }
        if (send == 0xFE or index + 1 >= 63) break;
        const receive = ram[index + 1];
        const command_at = index + 2;
        if (command_at + send > 63) break;
        const response_at = command_at + send;
        if (ram[command_at] == 1 and channel < ports.len and ports[channel].present and receive >= 4 and response_at + 4 <= 64) {
            const port = ports[channel];
            ram[response_at] = @truncate(port.buttons >> 8);
            ram[response_at + 1] = @truncate(port.buttons);
            ram[response_at + 2] = @bitCast(port.x);
            ram[response_at + 3] = @bitCast(port.y);
        }
        if (response_at + receive > 64) break;
        channel += 1;
        index = response_at + receive;
    }
}

test "a reset answers the controller type and does not set an error" {
    var ram: [64]u8 = @splat(0);
    const probe = [_]u8{ 0xFF, 0x01, 0x03, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFE };
    @memcpy(ram[0..probe.len], &probe);
    ram[63] = 1;
    var ports: [4]Port = @splat(.{});
    ports[0] = .{ .present = true };
    var save = save_mod.Save{};
    runJoybus(&ram, &ports, &save);
    try @import("std").testing.expect(ram[2] & 0xC0 == 0);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x05, 0x00, 0x02 }, ram[4..7]);
}

test "a pad read returns A and the stick, and an empty port sets no-device" {
    var ram: [64]u8 = @splat(0);
    ram[0] = 1;
    ram[1] = 4;
    ram[2] = 0x01;
    ram[7] = 1;
    ram[8] = 4;
    ram[9] = 0x01;
    ram[14] = 0xFE;
    ram[63] = 1;
    var ports: [4]Port = @splat(.{});
    ports[0] = .{ .present = true, .buttons = 0x8000, .x = 20, .y = -10 };
    var save = save_mod.Save{};
    runJoybus(&ram, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x80, 0x00, 0x14, 0xF6 }, ram[3..7]);
    try @import("std").testing.expect(ram[8] & 0x80 != 0);
    try @import("std").testing.expectEqual(@as(u8, 0), ram[63]);
}

test "an eeprom status block answers 4K and a blank read returns FF" {
    var status: [64]u8 = @splat(0);
    // Four channel skips put the probe on cartridge channel 4.
    const eeprom_probe = [_]u8{ 0x00, 0x00, 0x00, 0x00, 0xFF, 0x01, 0x03, 0x00, 0xFF, 0xFF, 0xFF, 0xFE };
    @memcpy(status[0..eeprom_probe.len], &eeprom_probe);
    status[63] = 1;
    var save = save_mod.Save{};
    var ports: [4]Port = @splat(.{});
    runJoybus(&status, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x00, 0x80, 0x00 }, status[8..11]);

    var read: [64]u8 = @splat(0);
    const eeprom_read = [_]u8{ 0x00, 0x00, 0x00, 0x00, 0x02, 0x08, 0x04, 0x00 };
    @memcpy(read[0..eeprom_read.len], &eeprom_read);
    read[16] = 0xFE;
    read[63] = 1;
    runJoybus(&read, &ports, &save);
    try @import("std").testing.expect(read[5] & 0x40 == 0);
    const blank: [8]u8 = @splat(0xFF);
    try @import("std").testing.expectEqualSlices(u8, &blank, read[8..16]);
}

test "a 16K EEPROM status block answers 00 C0" {
    var status: [64]u8 = @splat(0);
    const eeprom_probe = [_]u8{ 0x00, 0x00, 0x00, 0x00, 0xFF, 0x01, 0x03, 0x00, 0xFF, 0xFF, 0xFF, 0xFE };
    @memcpy(status[0..eeprom_probe.len], &eeprom_probe);
    status[63] = 1;
    var bytes: [save_mod.eeprom16_len]u8 = @splat(0xFF);
    var save = save_mod.Save{ .kind = .eeprom16, .bytes = &bytes };
    var ports: [4]Port = @splat(.{});
    runJoybus(&status, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x00, 0xC0, 0x00 }, status[8..11]);
}

test "a padded controller info probe is not answered as EEPROM" {
    var ram: [64]u8 = @splat(0);
    const probe = [_]u8{ 0xFF, 0x01, 0x03, 0x00, 0xFF, 0xFF, 0xFF, 0xFE };
    @memcpy(ram[0..probe.len], &probe);
    ram[63] = 1;
    var ports: [4]Port = @splat(.{});
    ports[0] = .{ .present = true };
    var save = save_mod.Save{};
    runJoybus(&ram, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x05, 0x00, 0x02 }, ram[4..7]);
}

test "a Controller Pak reports insert, then present, and returns its id block" {
    var ports: [4]Port = @splat(.{});
    ports[0] = .{ .present = true, .pak_present = true };
    var save = save_mod.Save{};

    var first: [64]u8 = @splat(0);
    const probe = [_]u8{ 0x01, 0x03, 0x00, 0xFE };
    @memcpy(first[0..probe.len], &probe);
    first[63] = 1;
    runJoybus(&first, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x05, 0x00, 0x03 }, first[3..6]);

    var again: [64]u8 = @splat(0);
    @memcpy(again[0..probe.len], &probe);
    again[63] = 1;
    runJoybus(&again, &ports, &save);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x05, 0x00, 0x01 }, again[3..6]);

    var read: [64]u8 = @splat(0);
    const id_addr: u16 = 0x20 | @as(u16, mempak.addressCrc(0x20));
    read[0] = 3;
    read[1] = 33;
    read[2] = 0x02;
    read[3] = @truncate(id_addr >> 8);
    read[4] = @truncate(id_addr);
    read[38] = 0xFE;
    read[63] = 1;
    runJoybus(&read, &ports, &save);
    try @import("std").testing.expectEqual(@as(u8, 0x01), read[5 + 0x19]);
    try @import("std").testing.expectEqual(@as(u8, 0x01), read[5 + 0x1A]);
    try @import("std").testing.expectEqual(mempak.dataCrc(read[5..37]), read[37]);
}
