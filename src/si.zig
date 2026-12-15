//! SI DMA and the four controller ports. PIF ROM reads are zero.

pub const Port = struct {
    present: bool = false,
    buttons: u16 = 0,
    x: i8 = 0,
    y: i8 = 0,
};

pub const Si = struct {
    dram: u32 = 0,
    status: u32 = 0,
    ram: [64]u8 = [_]u8{0} ** 64,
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

    pub fn writeReg(self: *Si, offset: u32, value: u32, rdram: []u8) bool {
        switch (offset) {
            0x00 => self.dram = value,
            0x04 => self.copy(rdram, false),
            0x10 => self.copy(rdram, true),
            0x18 => if (value & (1 << 12) != 0) {
                self.status &= ~@as(u32, 1 << 12);
            },
            else => return false,
        }
        return true;
    }

    fn copy(self: *Si, rdram: []u8, into_pif: bool) void {
        self.status &= ~@as(u32, 1);
        if (self.dram & 3 != 0 or @as(u64, self.dram) + 64 > rdram.len) return;
        if (into_pif) {
            @memcpy(self.ram[0..64], rdram[self.dram..][0..64]);
            runJoybus(&self.ram, &self.ports);
        } else {
            @memcpy(rdram[self.dram..][0..64], self.ram[0..64]);
        }
        self.status |= 1 << 12;
    }
};

pub fn runJoybus(ram: *[64]u8, ports: *const [4]Port) void {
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
        if (send == 0xFE or send == 0xFF) break;
        if (index + 1 >= 63) break;
        const receive = ram[index + 1];
        const command_at = index + 2;
        if (command_at + send > 63) break;
        const response_at = command_at + send;
        if (channel >= ports.len or !ports[channel].present) {
            ram[index + 1] |= 0x80;
        } else if (send == 0) {
            ram[index + 1] |= 0x40;
        } else switch (ram[command_at]) {
            0x00 => if (receive >= 3 and response_at + 3 <= 64) {
                ram[response_at] = 0x05;
                ram[response_at + 1] = 0;
                ram[response_at + 2] = 0;
            },
            0x01 => if (receive >= 4 and response_at + 4 <= 64) {
                const port = ports[channel];
                ram[response_at] = @truncate(port.buttons >> 8);
                ram[response_at + 1] = @truncate(port.buttons);
                ram[response_at + 2] = @bitCast(port.x);
                ram[response_at + 3] = @bitCast(port.y);
            },
            else => ram[index + 1] |= 0x40,
        }
        channel += 1;
        index = response_at + receive;
    }
    ram[63] = 0;
}

test "a pad read returns A and the stick, and an empty port sets no-device" {
    var ram = [_]u8{0} ** 64;
    ram[0] = 1;
    ram[1] = 4;
    ram[2] = 0x01;
    ram[7] = 1;
    ram[8] = 4;
    ram[9] = 0x01;
    ram[14] = 0xFE;
    ram[63] = 1;
    var ports = [_]Port{.{}} ** 4;
    ports[0] = .{ .present = true, .buttons = 0x8000, .x = 20, .y = -10 };
    runJoybus(&ram, &ports);
    try @import("std").testing.expectEqualSlices(u8, &.{ 0x80, 0x00, 0x14, 0xF6 }, ram[3..7]);
    try @import("std").testing.expect(ram[8] & 0x80 != 0);
    try @import("std").testing.expectEqual(@as(u8, 0), ram[63]);
}
