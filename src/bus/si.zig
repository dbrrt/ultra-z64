//! SI DMA and the four controller ports. PIF ROM reads are zero.

const save_mod = @import("../cart/save.zig");

pub const Port = struct {
    present: bool = false,
    buttons: u16 = 0,
    x: i8 = 0,
    y: i8 = 0,
};

pub const Si = struct {
    dram: u32 = 0,
    status: u32 = 0,
    ram: [64]u8 = @splat(0),
    ports: [4]Port = .{
        .{ .present = true },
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
            // The game writes the button command once. Later frames only read this buffer back.
            refreshPads(&self.ram, &self.ports);
            @memcpy(rdram[self.dram..][0..64], self.ram[0..64]);
        }
        self.status |= 1 << 12;
    }
};

pub fn runJoybus(ram: *[64]u8, ports: *const [4]Port, save: *save_mod.Save) void {
    if (ram[63] != 1) return;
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
        if (channel == 4 and (save.kind == .eeprom or save.kind == .none)) {
            if (send == 1 and receive >= 3 and response_at + 3 <= 64 and (ram[command_at] == 0 or ram[command_at] == 0xFF)) {
                ram[response_at] = 0x00;
                ram[response_at + 1] = 0x80;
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
                ram[response_at + 2] = 0x02; // pak absent
            },
            0x01 => if (receive >= 4 and response_at + 4 <= 64) {
                const port = ports[channel];
                ram[response_at] = @truncate(port.buttons >> 8);
                ram[response_at + 1] = @truncate(port.buttons);
                ram[response_at + 2] = @bitCast(port.x);
                ram[response_at + 3] = @bitCast(port.y);
            },
            // No accessory: answer with inverted CRC so the game does not take a bus error.
            0x02 => if (receive >= 1 and response_at + receive <= 64) {
                @memset(ram[response_at..][0..receive], 0);
                if (receive >= 33) ram[response_at + 32] = 0xFF;
            },
            0x03 => if (receive >= 1 and response_at < 64) {
                ram[response_at] = 0xFF;
            },
            else => ram[index + 1] |= 0x40,
        }
        channel += 1;
        index = response_at + receive;
    }
    ram[63] = 0;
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
