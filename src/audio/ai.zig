//! Audio samples. A length write copies before it returns. The caller owns the buffer.
//! While a full video field runs, a buffer then plays for as long as its samples last. One more can wait behind it.

pub const Ai = struct {
    address: u32 = 0,
    length: u32 = 0,
    enable: u32 = 0,
    period: u32 = 0,
    bit_period: u32 = 0,
    interrupt: bool = false,
    samples: []u8 = &.{},
    used: usize = 0,
    /// Retired instructions in one second, set by the machine while a full field runs. 0 finishes each buffer at once, which the short fixtures pin.
    pace: u32 = 0,
    /// Retired instructions left in the buffer that is playing, out of `span`.
    remain: u32 = 0,
    span: u32 = 0,
    playing: u32 = 0,
    /// Bytes in the buffer that waits. 0 is none.
    waiting: u32 = 0,

    /// Video clocks in one second. The sample period counts them.
    const video_rate: u64 = 48_681_812;

    pub const Write = enum { ok, absent, denied };

    pub fn read(self: *const Ai, offset: u32) ?u32 {
        return switch (offset) {
            0x00, 0x04, 0x08, 0x10, 0x14 => if (self.remain != 0) self.left() else self.length,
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
        // Both places are taken. The hardware drops this write, and software checks the full bit first.
        if (self.waiting != 0) {
            self.length = 0;
            return .ok;
        }
        if (@as(u64, self.address) + len > rdram.len) return .denied;
        if (self.used > self.samples.len or @as(usize, len) > self.samples.len - self.used) return .denied;
        const addr: usize = self.address;
        @memcpy(self.samples[self.used..][0..len], rdram[addr..][0..len]);
        self.used += len;
        self.length = 0;
        if (self.remain != 0) {
            self.waiting = len;
            return .ok;
        }
        self.start(len);
        return .ok;
    }

    /// The interrupt marks the start of a buffer, so software has that long to queue the next one.
    fn start(self: *Ai, len: u32) void {
        self.interrupt = true;
        if (self.pace == 0 or self.period == 0) return;
        const clocks = @as(u64, len / 4) * (self.period + 1);
        self.span = @intCast(@max(clocks * self.pace / video_rate, 1));
        self.remain = self.span;
        self.playing = len;
    }

    /// One retired instruction. True when the waiting buffer starts.
    pub fn retire(self: *Ai) bool {
        if (self.remain == 0) return false;
        self.remain -= 1;
        if (self.remain != 0 or self.waiting == 0) return false;
        const next = self.waiting;
        self.waiting = 0;
        self.start(next);
        return true;
    }

    fn left(self: *const Ai) u32 {
        return @intCast(@as(u64, self.playing) * self.remain / self.span & ~@as(u64, 7));
    }

    fn status(self: *const Ai) u32 {
        var word: u32 = (1 << 24) | (1 << 20);
        if (self.enable != 0) word |= 1 << 25;
        if (self.remain != 0) word |= 1 << 30;
        if (self.waiting != 0) word |= (1 << 31) | 1;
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

test "a paced buffer plays for its samples and the next one starts after it" {
    const testing = @import("std").testing;
    var rdram: [128]u8 = @splat(0x11);
    var samples: [512]u8 = @splat(0);
    var ai = Ai{ .samples = &samples, .pace = 46_875_000 };
    try stdOk(ai.write(0x10, 1103, &rdram));
    try stdOk(ai.write(0x08, 1, &rdram));
    try stdOk(ai.write(0x04, 128, &rdram));
    // 32 samples of 1104 video clocks are 34016 Count ticks.
    try testing.expect(ai.interrupt);
    try stdEqualInt(34016, ai.remain);
    try stdEqualInt(0x43100000, ai.read(0x0C).?);
    try stdEqualInt(128, ai.read(0x04).?);

    try stdOk(ai.write(0x0C, 0, &rdram));
    try stdOk(ai.write(0x04, 64, &rdram));
    try testing.expect(!ai.interrupt);
    try stdEqualInt(0xC3100001, ai.read(0x0C).?);
    try stdUsed(192, ai.used);
    // A third write finds both places taken and copies nothing.
    try stdOk(ai.write(0x04, 64, &rdram));
    try stdUsed(192, ai.used);

    for (0..17008) |_| try testing.expect(!ai.retire());
    try stdEqualInt(64, ai.read(0x04).?);
    for (0..17007) |_| try testing.expect(!ai.retire());
    try testing.expect(ai.retire());
    try testing.expect(ai.interrupt);
    try stdEqualInt(0x43100000, ai.read(0x0C).?);
    try stdEqualInt(17008, ai.remain);

    // The last buffer ends without an interrupt.
    ai.interrupt = false;
    for (0..17008) |_| try testing.expect(!ai.retire());
    try stdEqualInt(0x03100000, ai.read(0x0C).?);
    try stdEqualInt(0, ai.read(0x04).?);
    try testing.expect(!ai.interrupt);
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
