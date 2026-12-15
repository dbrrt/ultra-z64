//! VR4300 floating-point file. Denormal operands and results are unimplemented.

const std = @import("std");

pub const Cop1 = struct {
    f: [32]u64 = [_]u64{0} ** 32,
    fcsr: u32 = 0,

    pub const fir: u32 = 0x00000B00;
    pub const cause_e: u32 = 1 << 17;
    pub const enable_e: u32 = 1 << 21;
    const cond_bit: u32 = 1 << 23;
    const cause_v: u32 = 1 << 16;
    const cause_z: u32 = 1 << 15;
    const cause_i: u32 = 1 << 12;
    const enable_v: u32 = 1 << 11;
    const enable_z: u32 = 1 << 10;
    const enable_i: u32 = 1 << 7;
    const flag_v: u32 = 1 << 6;
    const flag_z: u32 = 1 << 5;
    const flag_i: u32 = 1 << 2;

    pub const Result = union(enum) {
        next,
        ri,
        fpe,
        gpr: u64,
        branch: struct { taken: bool, likely: bool },
    };

    pub fn exec(self: *Cop1, fr: bool, word: u32, rt_value: u64) Result {
        const op: u5 = @truncate(word >> 21);
        const ft: u5 = @truncate(word >> 16);
        const fs: u5 = @truncate(word >> 11);
        const fd: u5 = @truncate(word >> 6);
        const funct: u6 = @truncate(word);
        return switch (op) {
            0 => .{ .gpr = sext32(self.bits32(fr, fs)) },
            1 => .{ .gpr = self.bits64(fr, fs) },
            2 => self.cfc(fs),
            4 => {
                self.write32(fr, fs, @truncate(rt_value));
                return .next;
            },
            5 => {
                self.write64(fr, fs, rt_value);
                return .next;
            },
            6 => self.ctc(fs, @truncate(rt_value)),
            8 => .{ .branch = .{
                .taken = ((self.fcsr & cond_bit) != 0) == (((word >> 16) & 1) == 1),
                .likely = (word >> 17) & 1 == 1,
            } },
            16, 17, 20, 21 => self.operate(fr, op, ft, fs, fd, funct),
            else => .ri,
        };
    }

    pub fn bits32(self: *const Cop1, fr: bool, index: u5) u32 {
        if (fr or index & 1 == 0) return @truncate(self.f[index]);
        return @truncate(self.f[index - 1] >> 32);
    }

    pub fn bits64(self: *const Cop1, fr: bool, index: u5) u64 {
        return self.f[if (fr) index else index & ~@as(u5, 1)];
    }

    pub fn write32(self: *Cop1, fr: bool, index: u5, bits: u32) void {
        if (fr or index & 1 == 0) {
            self.f[index] = (self.f[index] & 0xFFFFFFFF00000000) | bits;
            return;
        }
        const even = index - 1;
        self.f[even] = (self.f[even] & 0xFFFFFFFF) | (@as(u64, bits) << 32);
    }

    pub fn write64(self: *Cop1, fr: bool, index: u5, bits: u64) void {
        self.f[if (fr) index else index & ~@as(u5, 1)] = bits;
    }

    fn cfc(self: *const Cop1, index: u5) Result {
        const value: u32 = switch (index) {
            0 => fir,
            31 => self.fcsr,
            else => return .ri,
        };
        return .{ .gpr = sext32(value) };
    }

    fn ctc(self: *Cop1, index: u5, value: u32) Result {
        switch (index) {
            0 => return .next,
            31 => {
                self.fcsr = value;
                return .next;
            },
            else => return .ri,
        }
    }

    fn operate(self: *Cop1, fr: bool, fmt: u5, ft: u5, fs: u5, fd: u5, funct: u6) Result {
        if (funct >= 48) return self.compare(fr, fmt, ft, fs, funct);
        const wide = fmt == 17 or fmt == 21;
        if (funct <= 7 or funct == 32 or funct == 33) {
            if (self.denormalSource(fr, fmt, fs) or (funct <= 3 and self.denormalSource(fr, fmt, ft))) {
                return self.unimplemented();
            }
        }
        const out: Bits = switch (funct) {
            0 => self.arith(fr, fmt, fs, ft, .add),
            1 => self.arith(fr, fmt, fs, ft, .sub),
            2 => self.arith(fr, fmt, fs, ft, .mul),
            3 => self.arith(fr, fmt, fs, ft, .div),
            4 => self.sqrt(fr, fmt, fs),
            5 => pack(self.sourceBits(fr, fmt, fs) & if (wide) ~@as(u64, 1 << 63) else 0x7FFFFFFF, wide),
            6 => pack(self.sourceBits(fr, fmt, fs), wide),
            7 => pack(self.sourceBits(fr, fmt, fs) ^ if (wide) @as(u64, 1 << 63) else 0x80000000, wide),
            8, 9, 10, 11, 12, 13, 14, 15 => return self.roundInt(fr, fmt, fs, fd, funct),
            32, 33, 36, 37 => return self.convert(fr, fmt, fs, fd, funct),
            else => return .ri,
        };
        return switch (out) {
            .bits => |payload| self.finish(fr, fd, payload.bits, payload.width),
            .flow => |flow| flow,
        };
    }

    const Width = enum { s, d };
    const Bits = union(enum) { bits: struct { bits: u64, width: Width }, flow: Result };
    const Op = enum { add, sub, mul, div };

    fn arith(self: *Cop1, fr: bool, fmt: u5, fs: u5, ft: u5, op: Op) Bits {
        if (fmt == 16) {
            const a: f32 = @bitCast(self.bits32(fr, fs));
            const b: f32 = @bitCast(self.bits32(fr, ft));
            const result: f32 = switch (op) {
                .add => a + b,
                .sub => a - b,
                .mul => a * b,
                .div => a / b,
            };
            if (op == .div and b == 0 and a == a) _ = self.sticky(cause_z, enable_z, flag_z);
            return .{ .bits = .{ .bits = @as(u32, @bitCast(result)), .width = .s } };
        }
        const a: f64 = @bitCast(self.bits64(fr, fs));
        const b: f64 = @bitCast(self.bits64(fr, ft));
        const result: f64 = switch (op) {
            .add => a + b,
            .sub => a - b,
            .mul => a * b,
            .div => a / b,
        };
        if (op == .div and b == 0 and !std.math.isNan(a)) _ = self.sticky(cause_z, enable_z, flag_z);
        return .{ .bits = .{ .bits = @as(u64, @bitCast(result)), .width = .d } };
    }

    fn sqrt(self: *Cop1, fr: bool, fmt: u5, fs: u5) Bits {
        if (fmt == 16) {
            const bits = self.bits32(fr, fs);
            const value: f32 = @bitCast(bits);
            if (value < 0 and !std.math.isNan(value)) {
                return if (self.sticky(cause_v, enable_v, flag_v)) .{ .flow = .fpe } else .{ .bits = .{ .bits = 0x7FC00000, .width = .s } };
            }
            return .{ .bits = .{ .bits = @as(u32, @bitCast(@sqrt(value))), .width = .s } };
        }
        const bits = self.bits64(fr, fs);
        const value: f64 = @bitCast(bits);
        if (value < 0 and !std.math.isNan(value)) {
            return if (self.sticky(cause_v, enable_v, flag_v)) .{ .flow = .fpe } else .{ .bits = .{ .bits = 0x7FF8000000000000, .width = .d } };
        }
        return .{ .bits = .{ .bits = @as(u64, @bitCast(@sqrt(value))), .width = .d } };
    }

    fn compare(self: *Cop1, fr: bool, fmt: u5, ft: u5, fs: u5, funct: u6) Result {
        if (self.denormalSource(fr, fmt, fs) or self.denormalSource(fr, fmt, ft)) return self.unimplemented();
        const unordered = if (fmt == 16) unord32(self.bits32(fr, fs), self.bits32(fr, ft)) else unord64(self.bits64(fr, fs), self.bits64(fr, ft));
        const less = if (fmt == 16) less32(self.bits32(fr, fs), self.bits32(fr, ft)) else less64(self.bits64(fr, fs), self.bits64(fr, ft));
        const equal = if (fmt == 16) eq32(self.bits32(fr, fs), self.bits32(fr, ft)) else eq64(self.bits64(fr, fs), self.bits64(fr, ft));
        if (funct & 8 != 0 and unordered and self.sticky(cause_v, enable_v, flag_v)) return .fpe;
        const cond = switch (funct & 7) {
            0 => false,
            1 => unordered,
            2 => equal,
            3 => unordered or equal,
            4 => less,
            5 => unordered or less,
            6 => less or equal,
            else => unordered or less or equal,
        };
        if (cond) self.fcsr |= cond_bit else self.fcsr &= ~cond_bit;
        return .next;
    }

    fn roundInt(self: *Cop1, fr: bool, fmt: u5, fs: u5, fd: u5, funct: u6) Result {
        if (self.denormalSource(fr, fmt, fs)) return self.unimplemented();
        const how: Round = switch (funct) {
            8, 12 => .nearest,
            9, 13 => .zero,
            10, 14 => .pos,
            else => .neg,
        };
        const long = funct <= 11;
        return self.writeInt(fr, fd, self.asF64(fr, fmt, fs), how, long);
    }

    fn convert(self: *Cop1, fr: bool, fmt: u5, fs: u5, fd: u5, funct: u6) Result {
        if (self.denormalSource(fr, fmt, fs)) return self.unimplemented();
        const value = self.asF64(fr, fmt, fs);
        if (std.math.isNan(value) and funct >= 36) return if (self.sticky(cause_v, enable_v, flag_v)) .fpe else self.storeInt(fr, fd, if (funct == 37) 0x7FFFFFFFFFFFFFFF else 0x7FFFFFFF, funct == 37);
        return switch (funct) {
            32 => self.finish(fr, fd, @as(u32, @bitCast(@as(f32, @floatCast(value)))), .s),
            33 => self.finish(fr, fd, @as(u64, @bitCast(value)), .d),
            36 => self.writeInt(fr, fd, value, self.mode(), false),
            37 => self.writeInt(fr, fd, value, self.mode(), true),
            else => .ri,
        };
    }

    fn writeInt(self: *Cop1, fr: bool, fd: u5, value: f64, how: Round, long: bool) Result {
        if (std.math.isNan(value) or std.math.isInf(value)) {
            if (self.sticky(cause_v, enable_v, flag_v)) return .fpe;
            return self.storeInt(fr, fd, if (long) 0x7FFFFFFFFFFFFFFF else 0x7FFFFFFF, long);
        }
        const rounded = applyRound(value, how);
        if (rounded != value) {
            if (self.sticky(cause_i, enable_i, flag_i)) return .fpe;
        }
        if (long) {
            if (rounded >= 9223372036854775808.0 or rounded < -9223372036854775808.0) {
                if (self.sticky(cause_v, enable_v, flag_v)) return .fpe;
                return self.storeInt(fr, fd, 0x7FFFFFFFFFFFFFFF, true);
            }
            const bits: i64 = @intFromFloat(rounded);
            return self.storeInt(fr, fd, @bitCast(bits), true);
        }
        if (rounded >= 2147483648.0 or rounded < -2147483648.0) {
            if (self.sticky(cause_v, enable_v, flag_v)) return .fpe;
            return self.storeInt(fr, fd, 0x7FFFFFFF, false);
        }
        const bits: i32 = @intFromFloat(rounded);
        return self.storeInt(fr, fd, @as(u32, @bitCast(bits)), false);
    }

    fn storeInt(self: *Cop1, fr: bool, fd: u5, bits: u64, long: bool) Result {
        if (long) self.write64(fr, fd, bits) else self.write32(fr, fd, @truncate(bits));
        return .next;
    }

    fn finish(self: *Cop1, fr: bool, fd: u5, bits: u64, width: Width) Result {
        const denormal = switch (width) {
            .s => denormal32(@truncate(bits)),
            .d => denormal64(bits),
        };
        if (denormal) return self.unimplemented();
        switch (width) {
            .s => self.write32(fr, fd, @truncate(bits)),
            .d => self.write64(fr, fd, bits),
        }
        return .next;
    }

    fn unimplemented(self: *Cop1) Result {
        self.fcsr |= cause_e;
        if (self.fcsr & enable_e != 0) return .fpe;
        return .next;
    }

    fn sticky(self: *Cop1, cause: u32, enable: u32, flag: u32) bool {
        self.fcsr |= cause | flag;
        return self.fcsr & enable != 0;
    }

    fn denormalSource(self: *const Cop1, fr: bool, fmt: u5, index: u5) bool {
        return switch (fmt) {
            16 => denormal32(self.bits32(fr, index)),
            17 => denormal64(self.bits64(fr, index)),
            else => false,
        };
    }

    fn sourceBits(self: *const Cop1, fr: bool, fmt: u5, index: u5) u64 {
        return if (fmt == 16) self.bits32(fr, index) else self.bits64(fr, index);
    }

    fn asF64(self: *const Cop1, fr: bool, fmt: u5, index: u5) f64 {
        return switch (fmt) {
            16 => @as(f32, @bitCast(self.bits32(fr, index))),
            17 => @bitCast(self.bits64(fr, index)),
            20 => @floatFromInt(@as(i32, @bitCast(self.bits32(fr, index)))),
            21 => @floatFromInt(@as(i64, @bitCast(self.bits64(fr, index)))),
            else => 0,
        };
    }

    fn mode(self: *const Cop1) Round {
        return switch (self.fcsr & 3) {
            1 => .zero,
            2 => .pos,
            3 => .neg,
            else => .nearest,
        };
    }
};

const Round = enum { nearest, zero, pos, neg };

fn pack(bits: u64, wide: bool) Cop1.Bits {
    return .{ .bits = .{ .bits = bits, .width = if (wide) .d else .s } };
}

fn applyRound(value: f64, how: Round) f64 {
    return switch (how) {
        .zero => @trunc(value),
        .pos => @ceil(value),
        .neg => @floor(value),
        .nearest => nearestEven(value),
    };
}

fn nearestEven(value: f64) f64 {
    const truncated = @trunc(value);
    var diff = value - truncated;
    if (diff < 0) diff = -diff;
    if (diff < 0.5) return truncated;
    if (diff > 0.5) return truncated + if (value > 0) @as(f64, 1) else -1;
    const whole: i64 = @intFromFloat(truncated);
    if (@mod(whole, 2) == 0) return truncated;
    return truncated + if (value > 0) @as(f64, 1) else -1;
}

fn denormal32(bits: u32) bool {
    return (bits >> 23) & 0xFF == 0 and bits & 0x7FFFFF != 0;
}

fn denormal64(bits: u64) bool {
    return (bits >> 52) & 0x7FF == 0 and bits & 0xFFFFFFFFFFFFF != 0;
}

fn sext32(value: u32) u64 {
    return @bitCast(@as(i64, @as(i32, @bitCast(value))));
}

fn unord32(a: u32, b: u32) bool {
    return std.math.isNan(@as(f32, @bitCast(a))) or std.math.isNan(@as(f32, @bitCast(b)));
}
fn unord64(a: u64, b: u64) bool {
    return std.math.isNan(@as(f64, @bitCast(a))) or std.math.isNan(@as(f64, @bitCast(b)));
}
fn less32(a: u32, b: u32) bool {
    if (unord32(a, b)) return false;
    return @as(f32, @bitCast(a)) < @as(f32, @bitCast(b));
}
fn less64(a: u64, b: u64) bool {
    if (unord64(a, b)) return false;
    return @as(f64, @bitCast(a)) < @as(f64, @bitCast(b));
}
fn eq32(a: u32, b: u32) bool {
    if (unord32(a, b)) return false;
    return @as(f32, @bitCast(a)) == @as(f32, @bitCast(b));
}
fn eq64(a: u64, b: u64) bool {
    if (unord64(a, b)) return false;
    return @as(f64, @bitCast(a)) == @as(f64, @bitCast(b));
}
