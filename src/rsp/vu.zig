//! RSP vector file. Lane 0 is the first two bytes in data memory.
//! Eight lanes move together. The 48-bit accumulator is a 16-bit high part over a 32-bit low part.

const std = @import("std");

const U16 = @Vector(8, u16);
const I16 = @Vector(8, i16);
const U32 = @Vector(8, u32);
const I32 = @Vector(8, i32);
const Mask = @Vector(8, bool);
const sixteen: @Vector(8, u5) = @splat(16);

pub const Vec = struct {
    lane: [8]u16 = @splat(0),

    /// Replace one lane and write the register whole. A narrow store makes the next wide load of the register wait for it.
    inline fn insert(self: *Vec, index: usize, value: u16) void {
        self.blend(@splat(value), lane_masks[index]);
    }

    inline fn blend(self: *Vec, value: U16, mask: U16) void {
        self.lane = (@as(U16, self.lane) & ~mask) | (value & mask);
    }
};

const lane_masks: [8]U16 = masks(1);
const pair_masks: [4]U16 = masks(2);
const half_masks: [2]U16 = masks(4);

/// Masks that each select one aligned group of `len` lanes.
fn masks(comptime len: usize) [8 / len]U16 {
    var out: [8 / len]U16 = undefined;
    for (&out, 0..) |*mask, group| {
        var lanes: [8]u16 = @splat(0);
        for (lanes[group * len ..][0..len]) |*lane| lane.* = 0xFFFF;
        mask.* = lanes;
    }
    return out;
}

pub const Vu = struct {
    v: [32]Vec align(64) = @splat(.{}),
    hi: [8]u16 align(16) = @splat(0),
    md: [8]u16 align(16) = @splat(0),
    lo: [8]u16 align(16) = @splat(0),
    vcol: [8]u16 align(16) = @splat(0),
    vcoh: [8]u16 align(16) = @splat(0),
    vccl: [8]u16 align(16) = @splat(0),
    vcch: [8]u16 align(16) = @splat(0),
    vce: [8]u16 align(16) = @splat(0),
    divin: u16 = 0,
    divout: u16 = 0,
    divdp: bool = false,

    pub fn exec(self: *Vu, dmem: []u8, gpr: *[32]u32, word: u32) bool {
        const op = word >> 26;
        if (op == 0x12 and word & (1 << 25) != 0) return self.compute(word);
        if (op == 0x32) return self.memop(dmem, gpr, word, false);
        if (op == 0x3A) return self.memop(dmem, gpr, word, true);
        return self.move(gpr, word);
    }

    pub fn move(self: *Vu, gpr: *[32]u32, word: u32) bool {
        const which = (word >> 21) & 31;
        const rt: u5 = @truncate(word >> 16);
        const vs: u5 = @truncate(word >> 11);
        const e: u32 = (word >> 7) & 15;
        const rd: u5 = @truncate(word >> 11);
        switch (which) {
            0 => {
                if (rt == 0) return false;
                const hi = byteOf(self.v[vs], e);
                const lo = byteOf(self.v[vs], e +% 1);
                const value: u16 = @as(u16, hi) << 8 | lo;
                gpr[rt] = sext16(value);
                return false;
            },
            2 => {
                if (rt == 0) return false;
                gpr[rt] = sext16(self.packFlags(rd));
                return false;
            },
            4 => {
                self.writeLanePair(&self.v[vs], e, gpr[rt]);
                return false;
            },
            6 => {
                self.unpackFlags(rd, gpr[rt]);
                return false;
            },
            else => return true,
        }
    }

    fn compute(self: *Vu, word: u32) bool {
        switch (@as(u6, @truncate(word))) {
            inline else => |funct| return self.operate(funct, word),
        }
    }

    /// One vector operation chosen at compile time. True for a reserved encoding.
    pub inline fn operate(self: *Vu, comptime funct: u6, word: u32) bool {
        const e: u32 = (word >> 21) & 15;
        const vs: usize = (word >> 11) & 31;
        const vd: usize = (word >> 6) & 31;
        const de: usize = (word >> 11) & 7;
        const vte = broadcast(&self.v[(word >> 16) & 31], e);
        const source = self.v[vs];
        switch (funct) {
            0x00 => self.vmulf(vd, source, vte, false),
            0x01 => self.vmulf(vd, source, vte, true),
            0x02 => self.vrnd(vd, vs, vte, false),
            0x03 => self.vmulq(vd, source, vte),
            0x04 => self.vmudl(vd, source, vte),
            0x05 => self.vmudm(vd, source, vte),
            0x06 => self.vmudn(vd, source, vte),
            0x07 => self.vmudh(vd, source, vte),
            0x08 => self.vmacf(vd, source, vte, false),
            0x09 => self.vmacf(vd, source, vte, true),
            0x0A => self.vrnd(vd, vs, vte, true),
            0x0B => self.vmacq(vd),
            0x0C => self.vmadl(vd, source, vte),
            0x0D => self.vmadm(vd, source, vte),
            0x0E => self.vmadn(vd, source, vte),
            0x0F => self.vmadh(vd, source, vte),
            0x10 => self.vadd(vd, source, vte),
            0x11 => self.vsub(vd, source, vte),
            0x13 => self.vabs(vd, source, vte),
            0x14 => self.vaddc(vd, source, vte),
            0x15 => self.vsubc(vd, source, vte),
            0x1D => self.vsaw(vd, e),
            0x20 => self.vlt(vd, source, vte),
            0x21 => self.veq(vd, source, vte),
            0x22 => self.vne(vd, source, vte),
            0x23 => self.vge(vd, source, vte),
            0x24 => self.vcl(vd, source, vte),
            0x25 => self.vch(vd, source, vte),
            0x26 => self.vcr(vd, source, vte),
            0x27 => self.vmrg(vd, source, vte),
            0x28 => self.logic(vd, source, vte, .@"and"),
            0x29 => self.logic(vd, source, vte, .nand),
            0x2A => self.logic(vd, source, vte, .@"or"),
            0x2B => self.logic(vd, source, vte, .nor),
            0x2C => self.logic(vd, source, vte, .xor),
            0x2D => self.logic(vd, source, vte, .nxor),
            0x30 => self.vrcp(vd, de, vte, e, false),
            0x31 => self.vrcp(vd, de, vte, e, true),
            0x32 => self.vrcph(vd, de, vte, e),
            0x33 => self.vmov(vd, de, vte),
            0x34 => self.vrsq(vd, de, vte, e, false),
            0x35 => self.vrsq(vd, de, vte, e, true),
            0x36 => self.vrsqh(vd, de, vte, e),
            0x37 => {},
            else => return true,
        }
        return false;
    }

    fn memop(self: *Vu, dmem: []u8, gpr: *[32]u32, word: u32, writing: bool) bool {
        switch (@as(u5, @truncate(word >> 11))) {
            inline 0...11 => |kind| if (writing) self.store(kind, dmem, gpr, word) else self.load(kind, dmem, gpr, word),
            else => return true,
        }
        return false;
    }

    pub inline fn load(self: *Vu, comptime kind: u5, dmem: []u8, gpr: *const [32]u32, word: u32) void {
        const vt: usize = (word >> 16) & 31;
        const e: u32 = (word >> 7) & 15;
        const imm: i32 = @as(i7, @bitCast(@as(u7, @truncate(word))));
        const base = gprBase(gpr, word);
        switch (kind) {
            0 => self.lbv(dmem, vt, base, imm, e),
            1 => self.lsv(dmem, vt, base, imm, e),
            2 => self.llv(dmem, vt, base, imm, e),
            3 => self.ldv(dmem, vt, base, imm, e),
            4 => self.lqv(dmem, vt, base, imm, e),
            5 => self.lrv(dmem, vt, base, imm, e),
            6 => self.lpv(dmem, vt, base, imm, e),
            7 => self.luv(dmem, vt, base, imm, e),
            8 => self.lhv(dmem, vt, base, imm, e),
            9 => self.lfv(dmem, vt, base, imm, e),
            10 => self.lwv(dmem, vt, base, imm, e),
            11 => self.ltv(dmem, vt, base, imm, e),
            else => comptime unreachable,
        }
    }

    pub inline fn store(self: *Vu, comptime kind: u5, dmem: []u8, gpr: *const [32]u32, word: u32) void {
        const vt: usize = (word >> 16) & 31;
        const e: u32 = (word >> 7) & 15;
        const imm: i32 = @as(i7, @bitCast(@as(u7, @truncate(word))));
        const base = gprBase(gpr, word);
        switch (kind) {
            0 => self.sbv(dmem, vt, base, imm, e),
            1 => self.ssv(dmem, vt, base, imm, e),
            2 => self.slv(dmem, vt, base, imm, e),
            3 => self.sdv(dmem, vt, base, imm, e),
            4 => self.sqv(dmem, vt, base, imm, e),
            5 => self.srv(dmem, vt, base, imm, e),
            6 => self.spv(dmem, vt, base, imm, e),
            7 => self.suv(dmem, vt, base, imm, e),
            8 => self.shv(dmem, vt, base, imm, e),
            9 => self.sfv(dmem, vt, base, imm, e),
            10 => self.swv(dmem, vt, base, imm, e),
            11 => self.stv(dmem, vt, base, imm, e),
            else => comptime unreachable,
        }
    }

    fn vmulf(self: *Vu, vd: usize, vs: Vec, vt: Vec, unsigned: bool) void {
        const product = signedLanes(vs) * signedLanes(vt);
        const round = Acc{ .low = @splat(0x8000), .high = @splat(0) };
        const acc = round.plus(.doubled(product));
        self.accStore(acc);
        self.v[vd].lane = if (unsigned) acc.unsignedMiddle() else acc.middle();
    }

    fn vmacf(self: *Vu, vd: usize, vs: Vec, vt: Vec, unsigned: bool) void {
        const acc = self.accLoad().plus(.doubled(signedLanes(vs) * signedLanes(vt)));
        self.accStore(acc);
        self.v[vd].lane = if (unsigned) acc.unsignedMiddle() else acc.middle();
    }

    fn vmudl(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        self.accStore(.{ .low = (wideLanes(vs) * wideLanes(vt)) >> sixteen, .high = @splat(0) });
        self.v[vd] = loVec(self);
    }

    fn vmudm(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        self.accStore(.extended(signedLanes(vs) * @as(I32, @bitCast(wideLanes(vt)))));
        self.v[vd] = mdVec(self);
    }

    fn vmudn(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        self.accStore(.extended(@as(I32, @bitCast(wideLanes(vs))) * signedLanes(vt)));
        self.v[vd] = loVec(self);
    }

    fn vmudh(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const acc = Acc.raised(signedLanes(vs) * signedLanes(vt));
        self.accStore(acc);
        self.v[vd].lane = acc.middle();
    }

    fn vmadh(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        // The product lands in bits 47:16 (same shift as vmudh) and the sum wraps at 48 bits.
        const acc = self.accLoad().plus(.raised(signedLanes(vs) * signedLanes(vt)));
        self.accStore(acc);
        self.v[vd].lane = acc.middle();
    }

    fn vmadl(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const acc = self.accLoad().plus(.{ .low = (wideLanes(vs) * wideLanes(vt)) >> sixteen, .high = @splat(0) });
        self.accStore(acc);
        self.v[vd].lane = acc.lowClamped();
    }

    fn vmadm(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const acc = self.accLoad().plus(.extended(signedLanes(vs) * @as(I32, @bitCast(wideLanes(vt)))));
        self.accStore(acc);
        self.v[vd].lane = acc.middle();
    }

    fn vmadn(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const acc = self.accLoad().plus(.extended(@as(I32, @bitCast(wideLanes(vs))) * signedLanes(vt)));
        self.accStore(acc);
        self.v[vd].lane = acc.lowClamped();
    }

    fn vmulq(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        for (0..8) |n| {
            var product = asI16(vs.lane[n]) * asI16(vt.lane[n]);
            if (product < 0) product += 31;
            self.hi[n] = @truncate(@as(u32, @bitCast(product)) >> 16);
            self.md[n] = @truncate(@as(u32, @bitCast(product)));
            self.lo[n] = 0;
            self.v[vd].lane[n] = clamp16(product >> 1) & ~@as(u16, 15);
        }
    }

    fn vmacq(self: *Vu, vd: usize) void {
        for (0..8) |n| {
            var product: i32 = @as(i32, asI16(self.hi[n])) << 16 | self.md[n];
            if (product < 0 and product & (1 << 5) == 0) product += 32 else if (product >= 32 and product & (1 << 5) == 0) product -= 32;
            self.hi[n] = @truncate(@as(u32, @bitCast(product)) >> 16);
            self.md[n] = @truncate(@as(u32, @bitCast(product)));
            self.v[vd].lane[n] = clamp16(product >> 1) & ~@as(u16, 15);
        }
    }

    fn vadd(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const carry: I32 = @intCast(@as(U16, self.vcol) & @as(U16, @splat(1)));
        const result = signedLanes(vs) + signedLanes(vt) + carry;
        self.lo = lowHalf(result);
        self.v[vd].lane = clampLanes(result);
        self.vcol = @splat(0);
        self.vcoh = @splat(0);
    }

    fn vsub(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const carry: I32 = @intCast(@as(U16, self.vcol) & @as(U16, @splat(1)));
        const result = signedLanes(vs) - signedLanes(vt) - carry;
        self.lo = lowHalf(result);
        self.v[vd].lane = clampLanes(result);
        self.vcol = @splat(0);
        self.vcoh = @splat(0);
    }

    fn vaddc(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const sum = @as(U16, vs.lane) +% @as(U16, vt.lane);
        self.lo = sum;
        self.vcol = ones(sum < @as(U16, vs.lane));
        self.vcoh = @splat(0);
        self.v[vd] = loVec(self);
    }

    fn vsubc(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        self.lo = a -% b;
        self.vcol = ones(a < b);
        self.vcoh = ones(a != b);
        self.v[vd] = loVec(self);
    }

    fn vabs(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        for (0..8) |n| {
            const sign = asI16(vs.lane[n]);
            const value = asI16(vt.lane[n]);
            if (sign < 0) {
                if (value == -32768) {
                    self.lo[n] = 0x8000;
                    self.v[vd].lane[n] = 0x7FFF;
                } else {
                    const negated: u16 = @bitCast(@as(i16, @truncate(-value)));
                    self.lo[n] = negated;
                    self.v[vd].lane[n] = negated;
                }
            } else if (sign > 0) {
                self.lo[n] = vt.lane[n];
                self.v[vd].lane[n] = vt.lane[n];
            } else {
                self.lo[n] = 0;
                self.v[vd].lane[n] = 0;
            }
        }
    }

    fn logic(self: *Vu, vd: usize, vs: Vec, vt: Vec, comptime op: enum { @"and", nand, @"or", nor, xor, nxor }) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        self.lo = switch (op) {
            .@"and" => a & b,
            .nand => ~(a & b),
            .@"or" => a | b,
            .nor => ~(a | b),
            .xor => a ^ b,
            .nxor => ~(a ^ b),
        };
        self.v[vd] = loVec(self);
    }

    fn vlt(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        const take = either(@as(I16, @bitCast(a)) < @as(I16, @bitCast(b)), both(a == b, both(set(self.vcol), set(self.vcoh))));
        self.choose(vd, take, vs, vt);
    }

    fn veq(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        const take = both(a == b, clear(self.vcoh));
        self.choose(vd, take, vs, vt);
    }

    fn vne(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        const take = either(a != b, set(self.vcoh));
        self.choose(vd, take, vs, vt);
    }

    fn vge(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        const take = either(@as(I16, @bitCast(a)) > @as(I16, @bitCast(b)), both(a == b, either(clear(self.vcol), clear(self.vcoh))));
        self.choose(vd, take, vs, vt);
    }

    fn vch(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a = signedLanes(vs);
        const b = signedLanes(vt);
        const zero: I32 = @splat(0);
        const opposite = (a ^ b) < zero;
        const sum = a + b;
        const gap = a - b;
        const result = @select(i32, opposite, sum, gap);
        const le = @select(bool, opposite, sum <= zero, b < zero);
        const ge = @select(bool, opposite, b < zero, gap >= zero);
        const flipped = lowHalf(-b);
        const near = @select(u16, sum <= zero, flipped, @as(U16, vs.lane));
        const far = @select(u16, gap >= zero, @as(U16, vt.lane), @as(U16, vs.lane));
        self.lo = @select(u16, opposite, near, far);
        self.vccl = ones(le);
        self.vcch = ones(ge);
        self.vcol = ones(opposite);
        self.vcoh = ones(both(result != zero, @as(U16, vs.lane) != ~@as(U16, vt.lane)));
        self.vce = ones(both(opposite, sum == @as(I32, @splat(-1))));
        self.v[vd] = loVec(self);
    }

    fn vcl(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a: U16 = vs.lane;
        const b: U16 = vt.lane;
        const none: U16 = @splat(0);
        const opposite = set(self.vcol);
        const sum = a +% b;
        const zero = sum == none;
        const no_carry = sum >= a;
        const fresh_le = @select(bool, set(self.vce), either(zero, no_carry), both(zero, no_carry));
        const le = @select(bool, both(opposite, clear(self.vcoh)), fresh_le, set(self.vccl));
        const ge = @select(bool, both(clear(self.vcol), clear(self.vcoh)), a >= b, set(self.vcch));
        self.lo = @select(u16, opposite, @select(u16, le, none -% b, a), @select(u16, ge, b, a));
        self.vccl = ones(le);
        self.vcch = ones(ge);
        self.vcol = @splat(0);
        self.vcoh = @splat(0);
        self.vce = @splat(0);
        self.v[vd] = loVec(self);
    }

    fn vcr(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        const a = signedLanes(vs);
        const b = signedLanes(vt);
        const zero: I32 = @splat(0);
        const opposite = (a ^ b) < zero;
        const le = @select(bool, opposite, a + b < zero, b < zero);
        const ge = @select(bool, opposite, b < zero, a >= b);
        const near = @select(u16, le, ~@as(U16, vt.lane), @as(U16, vs.lane));
        const far = @select(u16, ge, @as(U16, vt.lane), @as(U16, vs.lane));
        self.lo = @select(u16, opposite, near, far);
        self.vccl = ones(le);
        self.vcch = ones(ge);
        self.vcol = @splat(0);
        self.vcoh = @splat(0);
        self.vce = @splat(0);
        self.v[vd] = loVec(self);
    }

    fn vmrg(self: *Vu, vd: usize, vs: Vec, vt: Vec) void {
        self.lo = @select(u16, set(self.vccl), @as(U16, vs.lane), @as(U16, vt.lane));
        self.vcoh = @splat(0);
        self.vcol = @splat(0);
        self.v[vd] = loVec(self);
    }

    fn vmov(self: *Vu, vd: usize, de: usize, vt: Vec) void {
        self.v[vd].insert(de, vt.lane[de]);
        self.lo = vt.lane;
    }

    fn vsaw(self: *Vu, vd: usize, e: u32) void {
        self.v[vd].lane = switch (e) {
            0x8 => self.hi,
            0x9 => self.md,
            0xA => self.lo,
            else => @as([8]u16, @splat(0)),
        };
    }

    fn vrnd(self: *Vu, vd: usize, vs: usize, vt: Vec, negative: bool) void {
        for (0..8) |n| {
            var product: i64 = asI16(vt.lane[n]);
            if (vs & 1 == 1) product <<= 16;
            var acc: i64 = @bitCast(self.accGet(n) << 16);
            acc >>= 16;
            if (!negative and acc < 0) acc = clip48(acc + product);
            if (negative and acc >= 0) acc = clip48(acc + product);
            self.accSet(n, @bitCast(acc));
            self.v[vd].lane[n] = clamp16(@intCast(acc >> 16));
        }
    }

    fn vrcp(self: *Vu, vd: usize, de: usize, vt: Vec, e: u32, low: bool) void {
        self.storeDiv(vd, de, vt, reciprocal(self.recipInput(vt, e, low), false));
    }

    fn vrsq(self: *Vu, vd: usize, de: usize, vt: Vec, e: u32, low: bool) void {
        self.storeDiv(vd, de, vt, reciprocal(self.recipInput(vt, e, low), true));
    }

    /// The lane receives the low half of the 32-bit result. The divider output keeps the high half for the matching high instruction.
    fn storeDiv(self: *Vu, vd: usize, de: usize, vt: Vec, result: i32) void {
        const bits: u32 = @bitCast(result);
        self.divdp = false;
        self.divout = @truncate(bits >> 16);
        self.lo = vt.lane;
        self.v[vd].insert(de, @truncate(bits));
    }

    fn vrcph(self: *Vu, vd: usize, de: usize, vt: Vec, e: u32) void {
        self.lo = vt.lane;
        self.divdp = true;
        self.divin = vt.lane[e & 7];
        self.v[vd].insert(de, self.divout);
    }

    fn vrsqh(self: *Vu, vd: usize, de: usize, vt: Vec, e: u32) void {
        self.vrcph(vd, de, vt, e);
    }

    fn recipInput(self: *const Vu, vt: Vec, e: u32, low: bool) i32 {
        const lane = vt.lane[e & 7];
        if (low and self.divdp) return @as(i32, asI16(self.divin)) << 16 | lane;
        return asI16(lane);
    }

    fn lbv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        setByte(&self.v[vt], e, readByte(dmem, base +% @as(u32, @bitCast(imm))));
    }

    fn lsv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyIn(dmem, vt, base +% @as(u32, @bitCast(imm * 2)), e, e + 2);
    }

    fn llv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyIn(dmem, vt, base +% @as(u32, @bitCast(imm * 4)), e, @min(e + 4, 16));
    }

    fn ldv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyIn(dmem, vt, base +% @as(u32, @bitCast(imm * 8)), e, @min(e + 8, 16));
    }

    fn lqv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        const address = base +% @as(u32, @bitCast(imm * 16));
        self.copyIn(dmem, vt, address, e, @min(16 + e - (address & 15), 16));
    }

    fn lrv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const start: u32 = 16 -% ((address & 15) -% e);
        address &= ~@as(u32, 15);
        var offset = start;
        while (offset < 16) : (offset += 1) {
            setByte(&self.v[vt], offset, readByte(dmem, address));
            address +%= 1;
        }
    }

    fn lpv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.loadPacked(dmem, vt, base, imm, e, 8);
    }

    fn luv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.loadPacked(dmem, vt, base, imm, e, 7);
    }

    fn loadPacked(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32, shift: u4) void {
        var address = base +% @as(u32, @bitCast(imm * 8));
        const index: u32 = (address & 7) -% e;
        address &= ~@as(u32, 7);
        for (0..8) |offset| {
            const value: u16 = readByte(dmem, address +% (index +% @as(u32, @intCast(offset)) & 15));
            self.v[vt].lane[offset] = value << shift;
        }
    }

    fn lhv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const index: u32 = (address & 7) -% e;
        address &= ~@as(u32, 7);
        for (0..8) |offset| {
            const value: u16 = readByte(dmem, address +% (index +% @as(u32, @intCast(offset)) * 2 & 15));
            self.v[vt].lane[offset] = value << 7;
        }
    }

    fn lfv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const index: u32 = (address & 7) -% e;
        address &= ~@as(u32, 7);
        var tmp: Vec = .{};
        for (0..4) |offset| {
            const b0: u16 = readByte(dmem, address +% (index +% @as(u32, @intCast(offset)) * 4 & 15));
            const b1: u16 = readByte(dmem, address +% (index +% @as(u32, @intCast(offset)) * 4 +% 8 & 15));
            tmp.lane[offset] = b0 << 7;
            tmp.lane[offset + 4] = b1 << 7;
        }
        const end = @min(e + 8, 16);
        var offset = e;
        while (offset < end) : (offset += 1) setByte(&self.v[vt], offset, byteOf(tmp, offset));
    }

    fn lwv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const start = 16 - e;
        const end = e + 16;
        var offset = start;
        while (offset < end) : (offset += 1) {
            setByte(&self.v[vt], offset, readByte(dmem, address));
            address +%= 4;
        }
    }

    fn ltv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const begin = address & ~@as(u32, 7);
        address = begin +% ((e +% (address & 8)) & 15);
        const vtbase = vt & ~@as(usize, 7);
        var vtoff = e >> 1;
        for (0..8) |i| {
            setByte(&self.v[vtbase + vtoff], @intCast(i * 2), readByte(dmem, address));
            address +%= 1;
            if (address == begin + 16) address = begin;
            setByte(&self.v[vtbase + vtoff], @intCast(i * 2 + 1), readByte(dmem, address));
            address +%= 1;
            if (address == begin + 16) address = begin;
            vtoff = (vtoff + 1) & 7;
        }
    }

    fn sbv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        writeByte(dmem, base +% @as(u32, @bitCast(imm)), byteOf(self.v[vt], e));
    }

    fn ssv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyOut(dmem, vt, base +% @as(u32, @bitCast(imm * 2)), e, e + 2, 0);
    }

    fn slv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyOut(dmem, vt, base +% @as(u32, @bitCast(imm * 4)), e, e + 4, 0);
    }

    fn sdv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.copyOut(dmem, vt, base +% @as(u32, @bitCast(imm * 8)), e, e + 8, 0);
    }

    fn sqv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        const address = base +% @as(u32, @bitCast(imm * 16));
        const end = e + (16 - (address & 15));
        self.copyOut(dmem, vt, address, e, end, 0);
    }

    fn srv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const extra = address & 15;
        const shift = 16 - extra;
        address &= ~@as(u32, 15);
        self.copyOut(dmem, vt, address, e, e + extra, shift);
    }

    fn spv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.spack(dmem, vt, base, imm, e, false);
    }

    fn suv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        self.spack(dmem, vt, base, imm, e, true);
    }

    fn spack(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32, unsigned: bool) void {
        var address = base +% @as(u32, @bitCast(imm * 8));
        var offset = e;
        const end = e + 8;
        while (offset < end) : (offset += 1) {
            const wrapped = offset & 15;
            const value: u8 = if ((wrapped < 8) == !unsigned)
                byteOf(self.v[vt], (wrapped & 7) << 1)
            else
                @truncate(self.v[vt].lane[wrapped & 7] >> 7);
            writeByte(dmem, address, value);
            address +%= 1;
        }
    }

    fn shv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const index = address & 7;
        address &= ~@as(u32, 7);
        for (0..8) |offset| {
            const at = e + @as(u32, @intCast(offset)) * 2;
            const value: u8 = @truncate(@as(u16, byteOf(self.v[vt], at)) << 1 | byteOf(self.v[vt], at +% 1) >> 7);
            writeByte(dmem, address +% (index +% @as(u32, @intCast(offset)) * 2 & 15), value);
        }
    }

    fn sfv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const index = address & 7;
        address &= ~@as(u32, 7);
        const map: [4]u32 = switch (e) {
            0, 15 => .{ 0, 1, 2, 3 },
            1 => .{ 6, 7, 4, 5 },
            4 => .{ 1, 2, 3, 0 },
            5 => .{ 7, 4, 5, 6 },
            8 => .{ 4, 5, 6, 7 },
            11 => .{ 3, 0, 1, 2 },
            12 => .{ 5, 6, 7, 4 },
            else => {
                for (0..4) |part| writeByte(dmem, address +% (index +% @as(u32, @intCast(part)) * 4 & 15), 0);
                return;
            },
        };
        for (map, 0..) |lane, part| {
            writeByte(dmem, address +% (index +% @as(u32, @intCast(part)) * 4 & 15), @truncate(self.v[vt].lane[lane] >> 7));
        }
    }

    fn swv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        var index = address & 7;
        address &= ~@as(u32, 7);
        var offset = e;
        while (offset < e + 16) : (offset += 1) {
            writeByte(dmem, address +% (index & 15), byteOf(self.v[vt], offset));
            index +%= 1;
        }
    }

    fn stv(self: *Vu, dmem: []u8, vt: usize, base: u32, imm: i32, e: u32) void {
        var address = base +% @as(u32, @bitCast(imm * 16));
        const start = vt & ~@as(usize, 7);
        var element = 16 - (e & ~@as(u32, 1));
        var index = (address & 7) -% (e & ~@as(u32, 1));
        address &= ~@as(u32, 7);
        var offset = start;
        while (offset < start + 8) : (offset += 1) {
            writeByte(dmem, address +% (index & 15), byteOf(self.v[offset], element));
            index +%= 1;
            element +%= 1;
            writeByte(dmem, address +% (index & 15), byteOf(self.v[offset], element));
            index +%= 1;
            element +%= 1;
        }
    }

    fn copyIn(self: *Vu, dmem: []u8, vt: usize, start_addr: u32, start: u32, end: u32) void {
        const at = start_addr & 0xFFF;
        if (end <= 16 and start < end and at + (end - start) <= 0x1000) {
            const reg = &self.v[vt];
            // An aligned group of lanes goes in whole.
            switch (end - start) {
                2 => if (start & 1 == 0) return reg.insert(start >> 1, std.mem.readInt(u16, dmem[at..][0..2], .big)),
                4 => if (start & 3 == 0) {
                    const wide: @Vector(4, u32) = @splat(@bitCast(dmem[at..][0..4].*));
                    return reg.blend(std.mem.bigToNative(U16, @bitCast(wide)), pair_masks[start >> 2]);
                },
                8 => if (start & 7 == 0) {
                    const wide: @Vector(2, u64) = @splat(@bitCast(dmem[at..][0..8].*));
                    return reg.blend(std.mem.bigToNative(U16, @bitCast(wide)), half_masks[start >> 3]);
                },
                16 => {
                    reg.lane = std.mem.bigToNative(U16, @bitCast(dmem[at..][0..16].*));
                    return;
                },
                else => {},
            }
            var bytes = laneBytes(self.v[vt]);
            switch (end - start) {
                inline 2, 4, 8, 16 => |len| bytes[start..][0..len].* = dmem[at..][0..len].*,
                else => |len| for (bytes[start..end], dmem[at..][0..len]) |*to, from| {
                    to.* = from;
                },
            }
            self.v[vt].lane = std.mem.bigToNative(U16, @bitCast(bytes));
            return;
        }
        var address = start_addr;
        var offset = start;
        while (offset < end) : (offset += 1) {
            setByte(&self.v[vt], offset, readByte(dmem, address));
            address +%= 1;
        }
    }

    fn copyOut(self: *Vu, dmem: []u8, vt: usize, start_addr: u32, start: u32, end: u32, shift: u32) void {
        const at = start_addr & 0xFFF;
        const from = start +% shift;
        if (start < end and from + (end - start) <= 16 and at + (end - start) <= 0x1000) {
            const bytes = laneBytes(self.v[vt]);
            switch (end - start) {
                inline 2, 4, 8, 16 => |len| dmem[at..][0..len].* = bytes[from..][0..len].*,
                else => |len| for (dmem[at..][0..len], bytes[from..][0..len]) |*to, byte| {
                    to.* = byte;
                },
            }
            return;
        }
        var address = start_addr;
        var offset = start;
        while (offset < end) : (offset += 1) {
            writeByte(dmem, address, byteOf(self.v[vt], offset +% shift));
            address +%= 1;
        }
    }

    fn accGet(self: *const Vu, n: usize) u64 {
        return (@as(u64, self.hi[n]) << 32) | (@as(u64, self.md[n]) << 16) | self.lo[n];
    }

    fn accSet(self: *Vu, n: usize, value: u64) void {
        self.hi[n] = @truncate(value >> 32);
        self.md[n] = @truncate(value >> 16);
        self.lo[n] = @truncate(value);
    }

    fn accLoad(self: *const Vu) Acc {
        return .{ .low = @as(U32, @intCast(@as(U16, self.md))) << sixteen | @as(U32, @intCast(@as(U16, self.lo))), .high = self.hi };
    }

    fn accStore(self: *Vu, acc: Acc) void {
        self.hi = acc.high;
        self.md = @as(U16, @intCast(acc.low >> sixteen));
        self.lo = @as(U16, @truncate(acc.low));
    }

    /// Finish a compare: the taken lanes come from `vs`, and the flags it consumed clear.
    fn choose(self: *Vu, vd: usize, take: Mask, vs: Vec, vt: Vec) void {
        self.lo = @select(u16, take, @as(U16, vs.lane), @as(U16, vt.lane));
        self.vccl = ones(take);
        self.vcch = @splat(0);
        self.vcol = @splat(0);
        self.vcoh = @splat(0);
        self.v[vd] = loVec(self);
    }

    fn packFlags(self: *const Vu, rd: u5) u16 {
        const which = rd & 3;
        const hi = switch (which) {
            0 => self.vcoh,
            1 => self.vcch,
            else => @as([8]u16, @splat(0)),
        };
        const lo = switch (which) {
            0 => self.vcol,
            1 => self.vccl,
            else => self.vce,
        };
        var word: u16 = 0;
        for (0..8) |n| {
            if (flag(lo, n) == 1) word |= @as(u16, 1) << @intCast(n);
            if (flag(hi, n) == 1) word |= @as(u16, 1) << @intCast(8 + n);
        }
        return word;
    }

    fn unpackFlags(self: *Vu, rd: u5, value: u32) void {
        const which = rd & 3;
        for (0..8) |n| {
            const low_bit: u32 = @intFromBool(value & (@as(u32, 1) << @intCast(n)) != 0);
            const high_bit: u32 = @intFromBool(value & (@as(u32, 1) << @intCast(8 + n)) != 0);
            switch (which) {
                0 => {
                    setFlag(&self.vcol, n, low_bit);
                    setFlag(&self.vcoh, n, high_bit);
                },
                1 => {
                    setFlag(&self.vccl, n, low_bit);
                    setFlag(&self.vcch, n, high_bit);
                },
                else => setFlag(&self.vce, n, low_bit),
            }
        }
    }

    fn writeLanePair(self: *Vu, dest: *Vec, e: u32, value: u32) void {
        _ = self;
        if (e & 1 == 0) return dest.insert(e >> 1, @truncate(value));
        setByte(dest, e, @truncate(value >> 8));
        if (e != 15) setByte(dest, e + 1, @truncate(value));
    }
};

fn loVec(self: *const Vu) Vec {
    return .{ .lane = self.lo };
}

fn mdVec(self: *const Vu) Vec {
    return .{ .lane = self.md };
}

/// Eight 48-bit accumulators.
const Acc = struct {
    low: U32,
    high: U16,

    /// A 32-bit product, sign-extended.
    fn extended(product: I32) Acc {
        return .{ .low = @bitCast(product), .high = signs(product) };
    }

    /// Twice a 32-bit product. The doubled value needs 33 bits, so the sign comes from the product.
    fn doubled(product: I32) Acc {
        return .{ .low = @as(U32, @bitCast(product)) << @splat(1), .high = signs(product) };
    }

    /// A 32-bit product in bits 47:16.
    fn raised(product: I32) Acc {
        const raw: U32 = @bitCast(product);
        return .{ .low = raw << sixteen, .high = @intCast(raw >> sixteen) };
    }

    fn plus(a: Acc, b: Acc) Acc {
        const low = a.low +% b.low;
        return .{ .low = low, .high = a.high +% b.high +% ones(low < b.low) };
    }

    /// Bits 47:16 as a signed number.
    fn top(self: Acc) I32 {
        return @bitCast(@as(U32, @intCast(self.high)) << sixteen | self.low >> sixteen);
    }

    fn middle(self: Acc) U16 {
        return clampLanes(self.top());
    }

    fn lowClamped(self: Acc) U16 {
        const value = self.top();
        const under = value < @as(I32, @splat(-32768));
        const over = value > @as(I32, @splat(32767));
        const kept = @select(u16, over, @as(U16, @splat(0xFFFF)), @as(U16, @truncate(self.low)));
        return @select(u16, under, @as(U16, @splat(0)), kept);
    }

    /// Zero below zero. The unit compares only the sign bits of the high and middle parts, so a larger overflow is not clamped.
    fn unsignedMiddle(self: Acc) U16 {
        const md: U16 = @intCast(self.low >> sixteen);
        const zero: I16 = @splat(0);
        const kept = @select(u16, @as(I16, @bitCast(self.high ^ md)) < zero, @as(U16, @splat(0xFFFF)), md);
        return @select(u16, @as(I16, @bitCast(self.high)) < zero, @as(U16, @splat(0)), kept);
    }

    fn signs(product: I32) U16 {
        return @truncate(@as(U32, @bitCast(product >> @splat(31))));
    }
};

fn signedLanes(v: Vec) I32 {
    return @as(I16, @bitCast(v.lane));
}

fn wideLanes(v: Vec) U32 {
    return @as(U16, v.lane);
}

fn lowHalf(value: I32) U16 {
    return @truncate(@as(U32, @bitCast(value)));
}

fn clampLanes(value: I32) U16 {
    return lowHalf(@max(@as(I32, @splat(-32768)), @min(@as(I32, @splat(32767)), value)));
}

fn ones(mask: Mask) U16 {
    return @intFromBool(mask);
}

fn set(flags: [8]u16) Mask {
    return @as(U16, flags) & @as(U16, @splat(1)) != @as(U16, @splat(0));
}

fn clear(flags: [8]u16) Mask {
    return @as(U16, flags) & @as(U16, @splat(1)) == @as(U16, @splat(0));
}

fn both(a: Mask, b: Mask) Mask {
    return @select(bool, a, b, @as(Mask, @splat(false)));
}

fn either(a: Mask, b: Mask) Mask {
    return @select(bool, a, @as(Mask, @splat(true)), b);
}

/// The register as it lies in data memory.
fn laneBytes(v: Vec) [16]u8 {
    return @bitCast(std.mem.nativeToBig(U16, v.lane));
}

inline fn broadcast(v: *const Vec, e: u32) Vec {
    const a: U16 = v.lane;
    return .{ .lane = switch (@as(u4, @truncate(e))) {
        0, 1 => a,
        2 => @shuffle(u16, a, undefined, [8]i32{ 0, 0, 2, 2, 4, 4, 6, 6 }),
        3 => @shuffle(u16, a, undefined, [8]i32{ 1, 1, 3, 3, 5, 5, 7, 7 }),
        4 => @shuffle(u16, a, undefined, [8]i32{ 0, 0, 0, 0, 4, 4, 4, 4 }),
        5 => @shuffle(u16, a, undefined, [8]i32{ 1, 1, 1, 1, 5, 5, 5, 5 }),
        6 => @shuffle(u16, a, undefined, [8]i32{ 2, 2, 2, 2, 6, 6, 6, 6 }),
        7 => @shuffle(u16, a, undefined, [8]i32{ 3, 3, 3, 3, 7, 7, 7, 7 }),
        else => |lane| @splat(v.lane[lane - 8]),
    } };
}

fn byteOf(v: Vec, index: u32) u8 {
    const at = index & 15;
    const word = v.lane[at >> 1];
    return if (at & 1 == 0) @truncate(word >> 8) else @truncate(word);
}

fn setByte(v: *Vec, index: u32, value: u8) void {
    const at = index & 15;
    const lane = &v.lane[at >> 1];
    if (at & 1 == 0) lane.* = @as(u16, value) << 8 | (lane.* & 0xFF) else lane.* = (lane.* & 0xFF00) | value;
}

fn readByte(dmem: []u8, address: u32) u8 {
    return dmem[address & 0xFFF];
}

fn writeByte(dmem: []u8, address: u32, value: u8) void {
    dmem[address & 0xFFF] = value;
}

fn gprBase(gpr: *const [32]u32, word: u32) u32 {
    const index: u5 = @truncate(word >> 21);
    if (index == 0) return 0;
    return gpr[index];
}

fn asI16(value: u16) i32 {
    return @as(i16, @bitCast(value));
}

fn sext16(value: u16) u32 {
    return @bitCast(@as(i32, @as(i16, @bitCast(value))));
}

fn clamp16(value: i32) u16 {
    if (value < -32768) return 0x8000;
    if (value > 32767) return 0x7FFF;
    return @bitCast(@as(i16, @intCast(value)));
}

fn clip48(value: i64) i64 {
    const min: i64 = -(@as(i64, 1) << 47);
    const max: i64 = (@as(i64, 1) << 47) - 1;
    if (value < min) return min;
    if (value > max) return max;
    return value;
}

fn flag(bits: [8]u16, n: usize) u32 {
    return bits[n] & 1;
}

fn setFlag(bits: *[8]u16, n: usize, bit: u32) void {
    bits[n] = @truncate(bit & 1);
}

fn leadingZeros(value: u32) u5 {
    return @intCast(@clz(value));
}

fn reciprocal(input: i32, square: bool) i32 {
    const mask = input >> 31;
    var data = input ^ mask;
    if (input > -32768) data -= mask;
    if (data == 0) return 0x7FFFFFFF;
    if (input == -32768) return @bitCast(@as(u32, 0xFFFF0000));
    const shift: u5 = leadingZeros(@bitCast(data));
    const index: u32 = @truncate((@as(u64, @bitCast(@as(i64, data))) << shift & 0x7FC00000) >> 22);
    const entry: u32 = if (square) romRoot(index & 0x1FE | @as(u32, shift & 1)) else romRecip(index);
    var result: u32 = (0x10000 | entry) << 14;
    const down: u5 = if (square) @intCast((@as(u32, 31) - shift) >> 1) else 31 - shift;
    result = (result >> down) ^ @as(u32, @bitCast(mask));
    return @bitCast(result);
}

fn romRecip(index: u32) u16 {
    if (index == 0) return 0xFFFF;
    const denom: u64 = index + 512;
    return @truncate((((@as(u64, 1) << 34) / denom) + 1) >> 8);
}

fn romRoot(index: u32) u16 {
    var denom: u64 = index + 512;
    if (index & 1 == 1) denom >>= 1;
    const limit = ((@as(u64, 1) << 44) - 1) / denom;
    return @truncate(isqrt(limit) >> 1);
}

fn isqrt(n: u64) u64 {
    if (n < 2) return n;
    var x = n;
    var y = (x + 1) / 2;
    while (y < x) {
        x = y;
        y = (x + n / x) / 2;
    }
    return x;
}
