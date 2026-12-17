//! Audio samples. A length write copies before it returns. The caller owns the buffer.

pub const Ai = struct {
    address: u32 = 0,
    length: u32 = 0,
    enable: u32 = 0,
    period: u32 = 0,
    bit_period: u32 = 0,
    interrupt: bool = false,
    samples: []u8 = &.{},
    used: usize = 0,

    pub const Write = enum { ok, absent, denied };

    pub fn read(self: *const Ai, offset: u32) ?u32 {
        return switch (offset) {
            0x00, 0x04, 0x08, 0x10, 0x14 => self.length,
            0x0C => self.status(),
            else => null,
        };
    }

    pub fn write(self: *Ai, offset: u32, value: u32, rdram: []u8) Write {
        switch (offset) {
            0x00 => self.address = value & 0x00FFFFF8,
            0x04 => {
                self.length = value & 0x0003FFF8;
                return self.consume(rdram);
            },
            0x08 => self.enable = value & 1,
            0x0C => self.interrupt = false,
            0x10 => self.period = value & 0x3FFF,
            0x14 => self.bit_period = value & 0xF,
            else => return .absent,
        }
        return .ok;
    }

    fn consume(self: *Ai, rdram: []u8) Write {
        if (self.enable == 0 or self.length == 0) return .ok;
        const len = self.length;
        if (@as(u64, self.address) + len > rdram.len) return .denied;
        if (self.used > self.samples.len or @as(usize, len) > self.samples.len - self.used) return .denied;
        const addr: usize = self.address;
        @memcpy(self.samples[self.used..][0..len], rdram[addr..][0..len]);
        self.used += len;
        self.length = 0;
        self.interrupt = true;
        return .ok;
    }

    fn status(self: *const Ai) u32 {
        var word: u32 = (1 << 24) | (1 << 20);
        if (self.enable != 0) word |= 1 << 25;
        return word;
    }
};

test "32 stereo samples match and a second run matches" {
    var rdram: [256]u8 = @splat(0);
    for (0..128) |index| rdram[index] = @intCast(index);
    var first: [128]u8 = @splat(0xFF);
    var ai = Ai{};
    ai.samples = &first;
    try stdOk(ai.write(0x00, 0, &rdram));
    try stdOk(ai.write(0x08, 1, &rdram));
    try stdOk(ai.write(0x04, 128, &rdram));
    try stdEqual(rdram[0..128], first[0..]);
    try stdUsed(128, ai.used);
    try stdEqualInt(0, ai.length);
    try stdExpect(ai.interrupt);
    try stdEqualInt(0x03100000, ai.read(0x0C).?);
    try stdEqualInt(0, ai.read(0x04).?);

    var second: [128]u8 = @splat(0xFF);
    var again = Ai{};
    again.samples = &second;
    try stdOk(again.write(0x00, 0, &rdram));
    try stdOk(again.write(0x08, 1, &rdram));
    try stdOk(again.write(0x04, 128, &rdram));
    try stdEqual(first[0..], second[0..]);
}

test "a misaligned length keeps the aligned bytes" {
    var rdram: [128]u8 = @splat(0);
    for (0..128) |index| rdram[index] = @intCast(index);
    var samples: [128]u8 = @splat(0xFF);
    var ai = Ai{};
    ai.samples = &samples;
    try stdOk(ai.write(0x00, 7, &rdram));
    try stdEqualInt(0, ai.address);
    try stdOk(ai.write(0x08, 1, &rdram));
    try stdOk(ai.write(0x04, 131, &rdram));
    try stdEqual(rdram[0..128], samples[0..]);
    try stdEqualInt(0, ai.length);
}

test "the stored rate is reported and a register read returns the length" {
    var rdram: [128]u8 = @splat(0);
    var samples: [128]u8 = @splat(0);
    var ai = Ai{};
    ai.samples = &samples;
    try stdOk(ai.write(0x10, 1103, &rdram));
    try stdOk(ai.write(0x14, 15, &rdram));
    try stdEqualInt(1103, ai.period);
    try stdEqualInt(15, ai.bit_period);
    try stdOk(ai.write(0x08, 1, &rdram));
    try stdOk(ai.write(0x04, 128, &rdram));
    try stdEqualInt(0, ai.read(0x10).?);
    try stdEqualInt(0, ai.read(0x14).?);
    try stdEqualInt(0, ai.read(0x00).?);
    try stdEqualInt(0, ai.read(0x08).?);
    try stdEqualInt(1103, ai.period);
    try stdEqualInt(15, ai.bit_period);
    const before = samples[0];
    try stdOk(ai.write(0x0C, 0, &rdram));
    try stdExpect(!ai.interrupt);
    try stdU8(before, samples[0]);
    try stdUsed(128, ai.used);
}

test "a disabled length and a short buffer copy nothing" {
    var rdram: [128]u8 = @splat(0);
    for (0..128) |index| rdram[index] = @intCast(index);
    var samples: [128]u8 = @splat(0xA5);
    var ai = Ai{};
    ai.samples = &samples;
    try stdOk(ai.write(0x04, 128, &rdram));
    try stdU8(0xA5, samples[0]);
    try stdExpect(!ai.interrupt);
    try stdEqualInt(128, ai.length);
    try stdEqualInt(128, ai.read(0x10).?);

    try stdOk(ai.write(0x08, 1, &rdram));
    try stdOk(ai.write(0x04, 0, &rdram));
    try stdU8(0xA5, samples[0]);
    try stdExpect(!ai.interrupt);

    var short_buf: [64]u8 = @splat(0xA5);
    ai.samples = &short_buf;
    ai.used = 0;
    try stdDenied(ai.write(0x04, 128, &rdram));
    try stdU8(0xA5, short_buf[0]);
    try stdExpect(!ai.interrupt);

    var wide: [128]u8 = @splat(0xA5);
    ai.samples = &wide;
    ai.used = 0;
    var small: [64]u8 = @splat(0);
    try stdOk(ai.write(0x00, 0, &small));
    try stdDenied(ai.write(0x04, 128, &small));
    try stdU8(0xA5, wide[0]);
    try stdExpect(!ai.interrupt);
}

fn stdOk(actual: Ai.Write) !void {
    try @import("std").testing.expectEqual(Ai.Write.ok, actual);
}

fn stdDenied(actual: Ai.Write) !void {
    try @import("std").testing.expectEqual(Ai.Write.denied, actual);
}

fn stdExpect(ok: bool) !void {
    try @import("std").testing.expect(ok);
}

fn stdEqual(expected: []const u8, actual: []const u8) !void {
    try @import("std").testing.expectEqualSlices(u8, expected, actual);
}

fn stdU8(expected: u8, actual: u8) !void {
    try @import("std").testing.expectEqual(expected, actual);
}

fn stdUsed(expected: usize, actual: usize) !void {
    try @import("std").testing.expectEqual(expected, actual);
}

fn stdEqualInt(expected: u32, actual: u32) !void {
    try @import("std").testing.expectEqual(expected, actual);
}
