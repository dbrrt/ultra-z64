//! RSP data memory, instruction memory, and the scalar instruction set.
//! Multiply and divide write HI and LO. A likely branch can skip its slot.
//! A partial word merges into the bytes it covers.

const std = @import("std");
const bus = @import("../bus/bus.zig");
const mi_mod = @import("../bus/mi.zig");
const machine_mod = @import("../machine/machine.zig");
const rdp_mod = @import("../rdp/rdp.zig");
const vu_mod = @import("vu.zig");

pub const dmem_base: u32 = 0x04000000;
pub const imem_base: u32 = 0x04001000;
pub const reg_base: u32 = 0x04040000;
pub const pc_base: u32 = 0x04080000;
pub const bank_bytes: u32 = 0x1000;

const sp_pending: u32 = 1;

pub const Write = enum { ok, absent, denied };
pub const Retire = enum { retired, idle, stop };
const Branch = struct { target: u32, nullify: bool };
const Flow = union(enum) { next, stop, branch: Branch };
const Delay = struct { word: u32, target: u32, nullify: bool };

/// One instruction word with its handler chosen. `raw` is the word as it lies in instruction memory, so a write to that memory is noticed when the word is next run.
const Plan = struct { raw: u32 = 0, word: u32 = 0, kind: u8 = kind_special };

// A kind is a flat handler number: the primary opcode, or a base plus the field that picks the operation.
const kind_special: u8 = 0x40;
const kind_vector: u8 = 0x80;
const kind_vector_load: u8 = 0xC0;
const kind_vector_store: u8 = 0xD0;
const kind_vector_move: u8 = 0xE0;
/// Anything rare, and anything that can halt or stop. `execute` runs it.
const kind_other: u8 = 0xFF;

fn planned(raw: u32) Plan {
    const word = std.mem.bigToNative(u32, raw);
    const op: u8 = @intCast(word >> 26);
    const kind: u8 = switch (op) {
        0 => switch (word & 0x3F) {
            0x00, 0x02, 0x03, 0x04, 0x06, 0x07, 0x08, 0x20...0x27, 0x2A, 0x2B => |funct| kind_special + @as(u8, @intCast(funct)),
            else => kind_other,
        },
        2...7, 8...0x0F, 0x20, 0x21, 0x23, 0x24, 0x25, 0x28, 0x29, 0x2B => op,
        0x12 => if (word & (1 << 25) != 0) kind_vector + @as(u8, @intCast(word & 0x3F)) else kind_vector_move,
        0x32, 0x3A => blk: {
            const which: u8 = @truncate(word >> 11 & 31);
            if (which > 11) break :blk kind_other;
            break :blk (if (op == 0x32) kind_vector_load else kind_vector_store) + which;
        },
        else => kind_other,
    };
    return .{ .raw = raw, .word = word, .kind = kind };
}

pub const Rsp = struct {
    // Aligned so that a vector or an instruction word never crosses a cache line.
    dmem: [bank_bytes]u8 align(64) = @splat(0),
    imem: [bank_bytes]u8 align(64) = @splat(0),
    r: [32]u32 = @splat(0),
    pc: u32 = 0,
    halted: bool = true,
    broke: bool = false,
    sstep: bool = false,
    intbreak: bool = false,
    signals: u32 = 0,
    sem: u32 = 0,
    sp_addr: u32 = 0,
    ram_addr: u32 = 0,
    length: u32 = 0,
    pending_sp: ?u32 = null,
    pending_ram: ?u32 = null,
    delay: ?Delay = null,
    hi: u32 = 0,
    lo: u32 = 0,
    stopped: bool = false,
    dpc: ?*rdp_mod.Rdp = null,
    vu: vu_mod.Vu = .{},
    plans: [bank_bytes / 4]Plan = @splat(.{}),

    pub fn run(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, count: u32) u32 {
        var left = count;
        var retired: u32 = 0;
        while (left > 0) {
            switch (self.step(rdram, mi)) {
                .idle, .stop => break,
                .retired => {
                    retired += 1;
                    left -= 1;
                },
            }
        }
        return retired;
    }

    /// The graphics task starts after its list is built. Matching the main processor one instruction at a time ends the frame in the middle of that list, so the rest of the model is never drawn.
    pub fn pullAhead(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, dpc: *rdp_mod.Rdp, steps: u32) bool {
        _ = self.pull(rdram, mi, dpc, steps, false);
        return !self.stopped;
    }

    /// Run up to `steps` and return how many were taken. With `watch`, end after an instruction that changes the pending interrupts. A stop counts the instruction that stopped.
    pub fn pull(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, dpc: *rdp_mod.Rdp, steps: u32, watch: bool) u32 {
        const pending = mi.pending;
        const saved = self.dpc;
        self.dpc = dpc;
        defer self.dpc = saved;
        var left = steps;
        while (left > 0 and !self.halted and !self.stopped and !(watch and mi.pending != pending)) {
            // A single step and a slot whose word changed under it are rare. `step` runs those.
            if (self.sstep or (if (self.delay) |slot| slot.nullify or slot.word != self.fetch(self.pc) else false)) {
                _ = self.step(rdram, mi);
                left -= 1;
                continue;
            }
            left = self.sprint(rdram, mi, left);
            if (self.stopped) left -= 1;
        }
        return steps - left;
    }

    /// Run until `steps` run out, the processor halts or stops, single step turns on, or the pending interrupts change. Returns the steps left. The state afterwards matches `step` called once per instruction.
    fn sprint(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, steps: u32) u32 {
        const r = &self.r;
        // Register 0 reads as zero here without a test. The stored word comes back at the end.
        const kept = r[0];
        r[0] = 0;
        defer r[0] = kept;
        const pending = mi.pending;
        var left = steps;
        var pc = self.pc;
        var next = (pc +% 4) & 0xFFC;
        var in_slot = false;
        if (self.delay) |slot| {
            next = slot.target;
            in_slot = true;
            self.delay = null;
        }
        while (left > 0) {
            const plan = &self.plans[pc >> 2];
            const raw: u32 = @bitCast(self.imem[pc..][0..4].*);
            if (plan.raw != raw) plan.* = planned(raw);
            const word = plan.word;
            const a = r[rs(word)];
            const b = r[rt(word)];
            const imm = immediate(word);
            const amount: u5 = @truncate(word >> 6);
            const dest = rd(word);
            var go: Branch = undefined;
            branch: {
                switch (plan.kind) {
                    kind_special + 0x00 => r[dest] = b << amount,
                    kind_special + 0x02 => r[dest] = b >> amount,
                    kind_special + 0x03 => r[dest] = sra(b, amount),
                    kind_special + 0x04 => r[dest] = b << @as(u5, @truncate(a)),
                    kind_special + 0x06 => r[dest] = b >> @as(u5, @truncate(a)),
                    kind_special + 0x07 => r[dest] = sra(b, @truncate(a)),
                    kind_special + 0x08 => {
                        go = .{ .target = a & 0xFFC, .nullify = false };
                        break :branch;
                    },
                    kind_special + 0x20, kind_special + 0x21 => r[dest] = a +% b,
                    kind_special + 0x22, kind_special + 0x23 => r[dest] = a -% b,
                    kind_special + 0x24 => r[dest] = a & b,
                    kind_special + 0x25 => r[dest] = a | b,
                    kind_special + 0x26 => r[dest] = a ^ b,
                    kind_special + 0x27 => r[dest] = ~(a | b),
                    kind_special + 0x2A => r[dest] = @intFromBool(@as(i32, @bitCast(a)) < @as(i32, @bitCast(b))),
                    kind_special + 0x2B => r[dest] = @intFromBool(a < b),
                    2, 3 => {
                        if (plan.kind == 3 and !in_slot) r[31] = (pc +% 8) & 0xFFC;
                        go = .{ .target = jumpTarget(word), .nullify = false };
                        break :branch;
                    },
                    4...7 => {
                        const take = switch (plan.kind) {
                            4 => a == b,
                            5 => a != b,
                            6 => @as(i32, @bitCast(a)) <= 0,
                            else => @as(i32, @bitCast(a)) > 0,
                        };
                        go = .{ .target = if (take) (pc +% 4 +% (sext16(imm) << 2)) & 0xFFC else (pc +% 8) & 0xFFC, .nullify = false };
                        break :branch;
                    },
                    8, 9 => r[rt(word)] = a +% sext16(imm),
                    0x0A => r[rt(word)] = @intFromBool(@as(i32, @bitCast(a)) < @as(i32, @bitCast(sext16(imm)))),
                    0x0B => r[rt(word)] = @intFromBool(a < sext16(imm)),
                    0x0C => r[rt(word)] = a & imm,
                    0x0D => r[rt(word)] = a | imm,
                    0x0E => r[rt(word)] = a ^ imm,
                    0x0F => r[rt(word)] = @as(u32, imm) << 16,
                    0x20 => r[rt(word)] = @bitCast(@as(i32, @as(i8, @bitCast(@as(u8, @truncate(self.readWrap(a +% sext16(imm), 1))))))),
                    0x21 => r[rt(word)] = sext16(@truncate(self.readWrap(a +% sext16(imm), 2))),
                    0x23 => r[rt(word)] = self.readWrap(a +% sext16(imm), 4),
                    0x24 => r[rt(word)] = self.readWrap(a +% sext16(imm), 1),
                    0x25 => r[rt(word)] = self.readWrap(a +% sext16(imm), 2),
                    0x28 => self.writeWrap(a +% sext16(imm), b, 1),
                    0x29 => self.writeWrap(a +% sext16(imm), b, 2),
                    0x2B => self.writeWrap(a +% sext16(imm), b, 4),
                    inline kind_vector...kind_vector + 0x3F => |kind| if (self.vu.operate(kind - kind_vector, word)) return self.halt(pc, left),
                    inline kind_vector_load...kind_vector_load + 11 => |kind| self.vu.load(kind - kind_vector_load, &self.dmem, r, word),
                    inline kind_vector_store...kind_vector_store + 11 => |kind| self.vu.store(kind - kind_vector_store, &self.dmem, r, word),
                    kind_vector_move => if (self.vu.move(r, word)) return self.halt(pc, left),
                    else => {
                        if (in_slot and isBranch(word)) return self.halt(pc, left);
                        self.pc = pc;
                        switch (self.execute(rdram, mi, word)) {
                            .next => {},
                            .stop => return self.halt(pc, left),
                            .branch => |taken| {
                                go = .{ .target = taken.target & 0xFFC, .nullify = taken.nullify };
                                break :branch;
                            },
                        }
                        if (self.halted or self.sstep or mi.pending != pending) {
                            if (self.sstep) self.halted = true;
                            self.pc = next;
                            return left - 1;
                        }
                    },
                }
                r[0] = 0;
                left -= 1;
                in_slot = false;
                pc = next;
                next = (pc +% 4) & 0xFFC;
                continue;
            }
            if (in_slot) return self.halt(pc, left);
            left -= 1;
            pc = next;
            next = go.target;
            in_slot = true;
            if (go.nullify) {
                if (left == 0) {
                    self.delay = .{ .word = self.fetch(pc), .target = next, .nullify = true };
                    self.pc = pc;
                    return 0;
                }
                // The skipped slot still takes its step.
                left -= 1;
                in_slot = false;
                pc = next;
                next = (pc +% 4) & 0xFFC;
            }
        }
        if (in_slot) self.delay = .{ .word = self.fetch(pc), .target = next, .nullify = false };
        self.pc = pc;
        return 0;
    }

    fn halt(self: *Rsp, pc: u32, left: u32) u32 {
        self.pc = pc;
        self.stopped = true;
        return left;
    }

    pub fn step(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi) Retire {
        if (self.stopped) return .stop;
        if (self.halted) return .idle;
        if (self.delay) |slot| {
            self.delay = null;
            if (slot.nullify) {
                self.pc = slot.target;
                return self.retire();
            }
            if (isBranch(slot.word)) {
                self.stopped = true;
                return .stop;
            }
            switch (self.execute(rdram, mi, slot.word)) {
                .stop => {
                    self.stopped = true;
                    return .stop;
                },
                .next => self.pc = slot.target,
                .branch => {
                    self.stopped = true;
                    return .stop;
                },
            }
            return self.retire();
        }
        switch (self.execute(rdram, mi, self.fetch(self.pc))) {
            .stop => {
                self.stopped = true;
                return .stop;
            },
            .next => self.pc = (self.pc +% 4) & 0xFFC,
            .branch => |go| self.arm(go),
        }
        return self.retire();
    }

    pub fn readMem(self: *const Rsp, physical: u32, width: bus.Width) ?u64 {
        const len = width.bytes();
        if (offsetIn(physical, len, dmem_base)) |off| return readBe(self.dmem[off..][0..len]);
        if (offsetIn(physical, len, imem_base)) |off| return readBe(self.imem[off..][0..len]);
        return null;
    }

    pub fn writeMem(self: *Rsp, physical: u32, width: bus.Width, value: u64) bool {
        const len = width.bytes();
        if (offsetIn(physical, len, dmem_base)) |off| {
            writeBe(self.dmem[off..][0..len], value);
            return true;
        }
        if (offsetIn(physical, len, imem_base)) |off| {
            writeBe(self.imem[off..][0..len], value);
            return true;
        }
        return false;
    }

    pub fn readReg(self: *Rsp, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.sp_addr,
            0x04 => self.ram_addr,
            0x08, 0x0C => self.length,
            0x10 => self.status(),
            0x14, 0x18 => 0,
            0x1C => blk: {
                const old = self.sem;
                self.sem = 1;
                break :blk old;
            },
            0x20...0x3C => if (self.dpc) |dpc| dpc.readReg(offset - 0x20) else null,
            else => null,
        };
    }

    pub fn writeReg(self: *Rsp, offset: u32, value: u32, rdram: []u8, mi: *mi_mod.Mi) Write {
        switch (offset) {
            0x00 => self.pending_sp = value & 0x1FF8,
            0x04 => self.pending_ram = value & 0x00FFFFF8,
            0x08, 0x0C => if (!self.dma(rdram, offset == 0x08, value)) return .denied,
            0x10 => self.writeStatus(value, mi),
            0x14, 0x18 => {},
            0x1C => self.sem = value & 1,
            0x20...0x3C => {
                const dpc = self.dpc orelse return .absent;
                dpc.hold_dp = true;
                defer dpc.hold_dp = false;
                dpc.writeReg(offset - 0x20, value, rdram, &self.dmem, mi) catch return .ok;
            },
            else => return .absent,
        }
        return .ok;
    }

    pub fn writePc(self: *Rsp, value: u32) void {
        self.pc = value & 0xFFC;
        self.delay = null;
    }

    fn retire(self: *Rsp) Retire {
        if (self.sstep) self.halted = true;
        return .retired;
    }

    fn arm(self: *Rsp, go: Branch) void {
        const slot = (self.pc +% 4) & 0xFFC;
        self.delay = .{ .word = self.fetch(slot), .target = go.target & 0xFFC, .nullify = go.nullify };
        self.pc = slot;
    }

    fn execute(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, word: u32) Flow {
        const op = word >> 26;
        const source = rs(word);
        const target = rt(word);
        const imm = immediate(word);
        switch (op) {
            0 => return self.special(mi, word),
            1 => return self.regimm(word),
            2 => return jumped(jumpTarget(word), false),
            3 => {
                self.set(31, (self.pc +% 8) & 0xFFC);
                return jumped(jumpTarget(word), false);
            },
            4 => return self.condBranch(self.get(source) == self.get(target), imm, false),
            5 => return self.condBranch(self.get(source) != self.get(target), imm, false),
            6 => return self.condBranch(@as(i32, @bitCast(self.get(source))) <= 0, imm, false),
            7 => return self.condBranch(@as(i32, @bitCast(self.get(source))) > 0, imm, false),
            0x14 => return self.condBranch(self.get(source) == self.get(target), imm, true),
            0x15 => return self.condBranch(self.get(source) != self.get(target), imm, true),
            0x16 => return self.condBranch(@as(i32, @bitCast(self.get(source))) <= 0, imm, true),
            0x17 => return self.condBranch(@as(i32, @bitCast(self.get(source))) > 0, imm, true),
            8, 9 => {
                self.set(target, self.get(source) +% sext16(imm));
                return .next;
            },
            0x0A => return self.setLess(target, @as(i32, @bitCast(self.get(source))) < @as(i32, @bitCast(sext16(imm)))),
            0x0B => return self.setLess(target, self.get(source) < sext16(imm)),
            0x0C => {
                self.set(target, self.get(source) & imm);
                return .next;
            },
            0x0D => {
                self.set(target, self.get(source) | imm);
                return .next;
            },
            0x0E => {
                self.set(target, self.get(source) ^ imm);
                return .next;
            },
            0x0F => {
                self.set(target, @as(u32, imm) << 16);
                return .next;
            },
            0x10 => return self.cop0(rdram, mi, word),
            0x20 => return self.load(source, target, imm, 1, true),
            0x21 => return self.load(source, target, imm, 2, true),
            0x22 => return self.partial(source, target, imm, true, false),
            0x23 => return self.load(source, target, imm, 4, false),
            0x24 => return self.load(source, target, imm, 1, false),
            0x25 => return self.load(source, target, imm, 2, false),
            0x26 => return self.partial(source, target, imm, false, false),
            0x28 => return self.store(source, target, imm, 1),
            0x29 => return self.store(source, target, imm, 2),
            0x2A => return self.partial(source, target, imm, true, true),
            0x2B => return self.store(source, target, imm, 4),
            0x2E => return self.partial(source, target, imm, false, true),
            0x12, 0x32, 0x3A => return if (self.vu.exec(&self.dmem, &self.r, word)) .stop else .next,
            else => return .stop,
        }
    }

    fn special(self: *Rsp, mi: *mi_mod.Mi, word: u32) Flow {
        const source = rs(word);
        const target = rt(word);
        const dest = rd(word);
        const amount: u5 = @truncate(word >> 6);
        switch (word & 0x3F) {
            0x00 => {
                self.set(dest, self.get(target) << amount);
                return .next;
            },
            0x02 => {
                self.set(dest, self.get(target) >> amount);
                return .next;
            },
            0x03 => {
                self.set(dest, sra(self.get(target), amount));
                return .next;
            },
            0x04 => {
                self.set(dest, self.get(target) << @as(u5, @truncate(self.get(source))));
                return .next;
            },
            0x06 => {
                self.set(dest, self.get(target) >> @as(u5, @truncate(self.get(source))));
                return .next;
            },
            0x07 => {
                self.set(dest, sra(self.get(target), @truncate(self.get(source))));
                return .next;
            },
            0x08 => return jumped(self.get(source) & 0xFFC, false),
            0x09 => {
                const link = (self.pc +% 8) & 0xFFC;
                const go = self.get(source) & 0xFFC;
                self.set(dest, link);
                return jumped(go, false);
            },
            0x10 => {
                self.set(dest, self.hi);
                return .next;
            },
            0x11 => {
                self.hi = self.get(source);
                return .next;
            },
            0x12 => {
                self.set(dest, self.lo);
                return .next;
            },
            0x13 => {
                self.lo = self.get(source);
                return .next;
            },
            0x18 => {
                const prod = product(self.get(source), self.get(target), true);
                self.lo = prod.lo;
                self.hi = prod.hi;
                return .next;
            },
            0x19 => {
                const prod = product(self.get(source), self.get(target), false);
                self.lo = prod.lo;
                self.hi = prod.hi;
                return .next;
            },
            0x1A => {
                const quot = divide(self.get(source), self.get(target), true);
                self.lo = quot.lo;
                self.hi = quot.hi;
                return .next;
            },
            0x1B => {
                const quot = divide(self.get(source), self.get(target), false);
                self.lo = quot.lo;
                self.hi = quot.hi;
                return .next;
            },
            0x0D => {
                self.halted = true;
                self.broke = true;
                if (self.intbreak) mi.pending |= sp_pending;
                // A held full-sync raises DP on the graphics task-done break (signal 2). Yield (signal 1) must not, even when signal 2 is also set. Only dp_late counts — a yielded frame can leave pipe_busy set, and the audio task's done break must not retire the graphics RDP ownership.
                if ((self.signals & 2) == 0 and (self.signals & 4) != 0) if (self.dpc) |dpc| {
                    if (dpc.dp_late) {
                        dpc.dp_late = false;
                        dpc.pipe_busy = false;
                        mi.pending |= mi_mod.Mi.dp_bit;
                    }
                };
                return .next;
            },
            0x20, 0x21 => {
                self.set(dest, self.get(source) +% self.get(target));
                return .next;
            },
            0x22, 0x23 => {
                self.set(dest, self.get(source) -% self.get(target));
                return .next;
            },
            0x24 => {
                self.set(dest, self.get(source) & self.get(target));
                return .next;
            },
            0x25 => {
                self.set(dest, self.get(source) | self.get(target));
                return .next;
            },
            0x26 => {
                self.set(dest, self.get(source) ^ self.get(target));
                return .next;
            },
            0x27 => {
                self.set(dest, ~(self.get(source) | self.get(target)));
                return .next;
            },
            0x2A => return self.setLess(dest, @as(i32, @bitCast(self.get(source))) < @as(i32, @bitCast(self.get(target)))),
            0x2B => return self.setLess(dest, self.get(source) < self.get(target)),
            else => return .stop,
        }
    }

    fn regimm(self: *Rsp, word: u32) Flow {
        const which = rt(word);
        if (which == 0x10 or which == 0x11 or which == 0x12 or which == 0x13) self.set(31, (self.pc +% 8) & 0xFFC);
        const signed = @as(i32, @bitCast(self.get(rs(word))));
        const likely = which == 2 or which == 3 or which == 0x12 or which == 0x13;
        const take = switch (which) {
            0, 2, 0x10, 0x12 => signed < 0,
            1, 3, 0x11, 0x13 => signed >= 0,
            else => return .stop,
        };
        return self.condBranch(take, immediate(word), likely);
    }

    fn cop0(self: *Rsp, rdram: []u8, mi: *mi_mod.Mi, word: u32) Flow {
        const which = rs(word);
        const index = @as(u32, rd(word)) * 4;
        if (which == 0) {
            const value = self.readReg(index) orelse return .stop;
            self.set(rt(word), value);
            return .next;
        }
        if (which == 4) {
            return switch (self.writeReg(index, self.get(rt(word)), rdram, mi)) {
                .ok => .next,
                .absent, .denied => .stop,
            };
        }
        return .stop;
    }

    fn condBranch(self: *Rsp, take: bool, imm: u16, likely: bool) Flow {
        const target = if (take) self.branchTo(imm) else (self.pc +% 8) & 0xFFC;
        return jumped(target, likely and !take);
    }

    fn partial(self: *Rsp, base: u5, reg: u5, imm: u16, left: bool, writing: bool) Flow {
        const ea = (self.get(base) +% sext16(imm)) & 0xFFF;
        const aligned = ea & 0xFFC;
        const low: u2 = @truncate(ea);
        const old = self.readWrap(aligned, 4);
        if (writing) {
            const merged = if (left) mergeSwl(old, self.get(reg), low) else mergeSwr(old, self.get(reg), low);
            self.writeWrap(aligned, merged, 4);
            return .next;
        }
        const merged = if (left) mergeLwl(self.get(reg), old, low) else mergeLwr(self.get(reg), old, low);
        self.set(reg, merged);
        return .next;
    }

    fn branchTo(self: *const Rsp, imm: u16) u32 {
        const base: i32 = @intCast(self.pc +% 4);
        const off: i32 = @as(i32, @as(i16, @bitCast(imm))) * 4;
        return @as(u32, @bitCast(base +% off)) & 0xFFC;
    }

    fn load(self: *Rsp, base: u5, dest: u5, imm: u16, comptime n: u32, comptime signed: bool) Flow {
        var raw = self.readWrap(self.get(base) +% sext16(imm), n);
        if (signed and n < 4) {
            const shift: u5 = @intCast(32 - n * 8);
            raw = @bitCast(@as(i32, @bitCast(raw << shift)) >> shift);
        }
        self.set(dest, raw);
        return .next;
    }

    fn store(self: *Rsp, base: u5, src: u5, imm: u16, comptime n: u32) Flow {
        self.writeWrap(self.get(base) +% sext16(imm), self.get(src), n);
        return .next;
    }

    fn setLess(self: *Rsp, dest: u5, less: bool) Flow {
        self.set(dest, @intFromBool(less));
        return .next;
    }

    inline fn readWrap(self: *const Rsp, addr: u32, comptime n: u32) u32 {
        const at = addr & 0xFFF;
        if (at <= bank_bytes - n) return std.mem.readInt(@Int(.unsigned, n * 8), self.dmem[at..][0..n], .big);
        var value: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) value = (value << 8) | self.dmem[(addr +% i) & 0xFFF];
        return value;
    }

    inline fn writeWrap(self: *Rsp, addr: u32, value: u32, comptime n: u32) void {
        const at = addr & 0xFFF;
        if (at <= bank_bytes - n) return std.mem.writeInt(@Int(.unsigned, n * 8), self.dmem[at..][0..n], @truncate(value), .big);
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            const shift: u5 = @intCast((n - 1 - i) * 8);
            self.dmem[(addr +% i) & 0xFFF] = @truncate(value >> shift);
        }
    }

    fn dma(self: *Rsp, rdram: []u8, to_sp: bool, value: u32) bool {
        const row_bytes: u32 = (value & 0xFF8) + 8;
        const rows: u32 = ((value >> 12) & 0xFF) + 1;
        const skip: u32 = (value >> 20) & 0xFF8;
        const sp_raw = self.pending_sp orelse self.sp_addr;
        const ram_raw = self.pending_ram orelse self.ram_addr;
        const bank: u32 = sp_raw & 0x1000;
        const sp_off: u32 = sp_raw & 0xFFF;
        const ram0: u32 = ram_raw & 0x00FFFFF8;
        var probe: u64 = ram0;
        var row: u32 = 0;
        while (row < rows) : (row += 1) {
            if (probe + row_bytes > @as(u64, rdram.len)) return false;
            probe += row_bytes;
            if (row + 1 < rows) probe += skip;
        }
        const mem = if (bank == 0) &self.dmem else &self.imem;
        var sp_cursor: u32 = sp_off;
        var ram_cursor: u32 = ram0;
        row = 0;
        while (row < rows) : (row += 1) {
            if (sp_cursor + row_bytes <= bank_bytes) {
                const near = mem[sp_cursor..][0..row_bytes];
                const far = rdram[ram_cursor..][0..row_bytes];
                if (to_sp) @memcpy(near, far) else @memcpy(far, near);
            } else for (0..row_bytes) |step_at| {
                const i: u32 = @intCast(step_at);
                const sp_i: u32 = (sp_cursor +% i) & 0xFFF;
                const ram_i: usize = ram_cursor + i;
                if (to_sp) mem[sp_i] = rdram[ram_i] else rdram[ram_i] = mem[sp_i];
            }
            sp_cursor = (sp_cursor +% row_bytes) & 0xFFF;
            ram_cursor += row_bytes;
            if (row + 1 < rows) ram_cursor += skip;
        }
        self.sp_addr = bank | sp_cursor;
        self.ram_addr = ram_cursor & 0x00FFFFFF;
        self.length = (skip << 20) | 0xFF8;
        self.pending_sp = null;
        self.pending_ram = null;
        return true;
    }

    fn status(self: *const Rsp) u32 {
        var word: u32 = 0;
        if (self.halted) word |= 1;
        if (self.broke) word |= 2;
        if (self.sstep) word |= 1 << 5;
        if (self.intbreak) word |= 1 << 6;
        word |= (self.signals & 0xFF) << 7;
        return word;
    }

    fn writeStatus(self: *Rsp, value: u32, mi: *mi_mod.Mi) void {
        const set_halt = (value & 2) != 0;
        const clr_halt = (value & 1) != 0;
        if (set_halt != clr_halt) self.halted = set_halt;
        if ((value & 4) != 0) self.broke = false;
        const set_intr = (value & (1 << 4)) != 0;
        const clr_intr = (value & (1 << 3)) != 0;
        if (set_intr != clr_intr) {
            if (set_intr) mi.pending |= sp_pending else mi.pending &= ~sp_pending;
        }
        const set_step = (value & (1 << 6)) != 0;
        const clr_step = (value & (1 << 5)) != 0;
        if (set_step != clr_step) self.sstep = set_step;
        const set_ib = (value & (1 << 8)) != 0;
        const clr_ib = (value & (1 << 7)) != 0;
        if (set_ib != clr_ib) self.intbreak = set_ib;
        var sig: u5 = 0;
        while (sig < 8) : (sig += 1) {
            const clr_bit: u5 = 9 + sig * 2;
            const raise = (value & (@as(u32, 1) << (clr_bit + 1))) != 0;
            const lower = (value & (@as(u32, 1) << clr_bit)) != 0;
            if (raise != lower) {
                const mask: u32 = @as(u32, 1) << sig;
                if (raise) self.signals |= mask else self.signals &= ~mask;
            }
        }
        if (set_step and !clr_step and !clr_halt and !self.halted) self.halted = true;
    }

    fn fetch(self: *const Rsp, pc: u32) u32 {
        const at = pc & 0xFFC;
        return std.mem.readInt(u32, self.imem[at..][0..4], .big);
    }

    fn get(self: *const Rsp, reg: u5) u32 {
        if (reg == 0) return 0;
        return self.r[reg];
    }

    fn set(self: *Rsp, reg: u5, value: u32) void {
        if (reg == 0) return;
        self.r[reg] = value;
    }
};

fn isBranch(word: u32) bool {
    const op = word >> 26;
    if (op == 0) {
        const funct = word & 0x3F;
        return funct == 0x08 or funct == 0x09;
    }
    if (op == 1) {
        const which = (word >> 16) & 31;
        return which <= 3 or (which >= 0x10 and which <= 0x13);
    }
    return (op >= 2 and op <= 7) or (op >= 0x14 and op <= 0x17);
}

fn jumped(target: u32, nullify: bool) Flow {
    return .{ .branch = .{ .target = target, .nullify = nullify } };
}

const Pair = struct { lo: u32, hi: u32 };

fn product(left: u32, right: u32, signed: bool) Pair {
    if (signed) {
        const wide = @as(i64, @as(i32, @bitCast(left))) * @as(i64, @as(i32, @bitCast(right)));
        const bits: u64 = @bitCast(wide);
        return .{ .lo = @truncate(bits), .hi = @truncate(bits >> 32) };
    }
    const wide = @as(u64, left) * @as(u64, right);
    return .{ .lo = @truncate(wide), .hi = @truncate(wide >> 32) };
}

fn divide(left: u32, right: u32, signed: bool) Pair {
    if (right == 0) {
        const negative = signed and @as(i32, @bitCast(left)) < 0;
        return .{ .lo = if (negative) 1 else 0xFFFFFFFF, .hi = left };
    }
    if (signed and left == 0x80000000 and right == 0xFFFFFFFF) return .{ .lo = left, .hi = 0 };
    if (signed) {
        const ns: i32 = @bitCast(left);
        const ds: i32 = @bitCast(right);
        return .{ .lo = @bitCast(@divTrunc(ns, ds)), .hi = @bitCast(@rem(ns, ds)) };
    }
    return .{ .lo = left / right, .hi = left % right };
}

fn mergeLwl(old: u32, word: u32, low: u2) u32 {
    const shift: u5 = @as(u5, low) << 3;
    const mask = @as(u32, 0xFFFFFFFF) << shift;
    return (old & ~mask) | ((word << shift) & mask);
}

fn mergeLwr(old: u32, word: u32, low: u2) u32 {
    const shift: u5 = (@as(u5, 3) - @as(u5, low)) << 3;
    const mask = @as(u32, 0xFFFFFFFF) >> shift;
    return (old & ~mask) | ((word >> shift) & mask);
}

fn mergeSwl(old: u32, data: u32, low: u2) u32 {
    const shift: u5 = @as(u5, low) << 3;
    const mask = @as(u32, 0xFFFFFFFF) >> shift;
    return (old & ~mask) | ((data >> shift) & mask);
}

fn mergeSwr(old: u32, data: u32, low: u2) u32 {
    const shift: u5 = (@as(u5, 3) - @as(u5, low)) << 3;
    const mask = @as(u32, 0xFFFFFFFF) << shift;
    return (old & ~mask) | ((data << shift) & mask);
}

fn jumpTarget(word: u32) u32 {
    return ((word & 0x03FFFFFF) << 2) & 0xFFC;
}

fn rs(word: u32) u5 {
    return @truncate(word >> 21);
}

fn rt(word: u32) u5 {
    return @truncate(word >> 16);
}

fn rd(word: u32) u5 {
    return @truncate(word >> 11);
}

fn immediate(word: u32) u16 {
    return @truncate(word);
}

fn sext16(imm: u16) u32 {
    return @bitCast(@as(i32, @as(i16, @bitCast(imm))));
}

fn sra(value: u32, amount: u5) u32 {
    return @bitCast(@as(i32, @bitCast(value)) >> amount);
}

fn offsetIn(physical: u32, len: u32, base: u32) ?u32 {
    if (physical < base) return null;
    const off = physical - base;
    if (off >= bank_bytes or len > bank_bytes - off) return null;
    return off;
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

fn putWords(bank: []u8, words: []const u32) void {
    for (words, 0..) |word, index| {
        std.mem.writeInt(u32, bank[index * 4 ..][0..4], word, .big);
    }
}

fn fresh() !machine_mod.Machine {
    return machine_mod.Machine.init(std.testing.allocator, &.{}, machine_mod.rdram_4mib);
}

fn wordAt(bytes: []const u8) u32 {
    return std.mem.readInt(u32, bytes[0..4], .big);
}

test "the fixture stores the sum and a second run matches" {
    const first = try runSum();
    const second = try runSum();
    try std.testing.expectEqual(@as(u32, 5), first);
    try std.testing.expectEqual(first, second);
}

fn runSum() !u32 {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u32, m.rsp.dmem[0..4], 2, .big);
    std.mem.writeInt(u32, m.rsp.dmem[4..8], 3, .big);
    putWords(&m.rsp.imem, &.{ 0x8C010000, 0x8C020004, 0x00221821, 0xAC030008, 0x0000000D });
    try std.testing.expectEqual(@as(u32, 0), m.rsp.run(m.rdram, &m.mi, 5));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x10, 1, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 5), m.rsp.run(m.rdram, &m.mi, 5));
    try std.testing.expect(m.rsp.halted);
    try std.testing.expect(m.rsp.broke);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expect(m.mi.pending & sp_pending == 0);
    return wordAt(m.rsp.dmem[8..12]);
}

test "register 0 stays zero and the program counter wraps" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.r[0] = 99;
    m.rsp.r[1] = 5;
    putWords(&m.rsp.imem, &.{ 0x00210021, 0x00011021 });
    std.mem.writeInt(u32, m.rsp.imem[0xFFC..][0..4], 0x34010001, .big);
    m.rsp.pc = 0xFFC;
    m.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 3), m.rsp.run(m.rdram, &m.mi, 3));
    try std.testing.expectEqual(@as(u32, 1), m.rsp.r[1]);
    try std.testing.expectEqual(@as(u32, 1), m.rsp.r[2]);
    try std.testing.expectEqual(@as(u32, 99), m.rsp.r[0]);
    try std.testing.expectEqual(@as(u32, 8), m.rsp.pc);
}

test "delay slots, missing opcodes, wrapping add, and a misaligned load" {
    var m = try fresh();
    defer m.deinit();
    // beq r0, r0, +1; ori r2, r0, 7; break
    putWords(&m.rsp.imem, &.{ 0x10000001, 0x34020007, 0x0000000D });
    m.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 3), m.rsp.run(m.rdram, &m.mi, 4));
    try std.testing.expectEqual(@as(u32, 7), m.rsp.r[2]);
    try std.testing.expect(m.rsp.halted);

    var slot = try fresh();
    defer slot.deinit();
    putWords(&slot.rsp.imem, &.{ 0x10000001, 0x10000001, 0x34010001 });
    slot.rsp.halted = false;
    _ = slot.rsp.run(slot.rdram, &slot.mi, 4);
    try std.testing.expect(slot.rsp.stopped);
    try std.testing.expectEqual(@as(u32, 0), slot.rsp.r[1]);
    try std.testing.expectEqual(@as(u32, 4), slot.rsp.pc);

    var missing = try fresh();
    defer missing.deinit();
    missing.rsp.r[3] = 9;
    putWords(&missing.rsp.imem, &.{0x00001801});
    missing.rsp.halted = false;
    _ = missing.rsp.run(missing.rdram, &missing.mi, 2);
    try std.testing.expect(missing.rsp.stopped);
    try std.testing.expectEqual(@as(u32, 9), missing.rsp.r[3]);
    try std.testing.expectEqual(@as(u32, 0), missing.rsp.pc);

    var vector = try fresh();
    defer vector.deinit();
    vector.rsp.r[2] = 4;
    putWords(&vector.rsp.imem, &.{0x4A00003E});
    vector.rsp.halted = false;
    _ = vector.rsp.run(vector.rdram, &vector.mi, 1);
    try std.testing.expect(vector.rsp.stopped);
    try std.testing.expectEqual(@as(u32, 4), vector.rsp.r[2]);

    var wrapped = try fresh();
    defer wrapped.deinit();
    // lui r1, 0x8000; add r2, r1, r1; break
    putWords(&wrapped.rsp.imem, &.{ 0x3C018000, 0x00211020, 0x0000000D });
    wrapped.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 3), wrapped.rsp.run(wrapped.rdram, &wrapped.mi, 3));
    try std.testing.expectEqual(@as(u32, 0), wrapped.rsp.r[2]);
    try std.testing.expect(!wrapped.rsp.stopped);

    var mis = try fresh();
    defer mis.deinit();
    mis.rsp.dmem[0] = 0x11;
    mis.rsp.dmem[1] = 0x22;
    mis.rsp.dmem[2] = 0x33;
    mis.rsp.dmem[3] = 0x44;
    mis.rsp.dmem[4] = 0x55;
    putWords(&mis.rsp.imem, &.{0x8C010001}); // lw r1, 1(r0)
    mis.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 1), mis.rsp.run(mis.rdram, &mis.mi, 1));
    try std.testing.expectEqual(@as(u32, 0x22334455), mis.rsp.r[1]);
}

test "a transfer round trip, a skipped row, and a range error" {
    var m = try fresh();
    defer m.deinit();
    const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
    @memcpy(m.rdram[0..8], &bytes);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0x10, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 0), m.rsp.readReg(0x00).?);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x04, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x08, 0, m.rdram, &m.mi));
    try std.testing.expectEqualSlices(u8, &bytes, m.rsp.dmem[0..8]);
    try std.testing.expectEqual(@as(u32, 8), m.rsp.sp_addr);
    try std.testing.expectEqual(@as(u32, 8), m.rsp.ram_addr);
    try std.testing.expectEqual(@as(u32, 0xFF8), m.rsp.length);
    try std.testing.expectEqual(@as(u32, 0), m.rsp.status() & 0x1C);

    var imem = try fresh();
    defer imem.deinit();
    std.mem.writeInt(u32, imem.rdram[0..4], 0x11111111, .big);
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x00, 0x1000, imem.rdram, &imem.mi));
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x04, 0, imem.rdram, &imem.mi));
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x08, 0, imem.rdram, &imem.mi));
    try std.testing.expectEqual(@as(u32, 0x11111111), std.mem.readInt(u32, imem.rsp.imem[0..4], .big));
    try std.testing.expect(imem.rsp.halted);
    std.mem.writeInt(u32, imem.rdram[0..4], 0x22222222, .big);
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x00, 0x1000, imem.rdram, &imem.mi));
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x04, 0, imem.rdram, &imem.mi));
    try std.testing.expectEqual(Write.ok, imem.rsp.writeReg(0x08, 0, imem.rdram, &imem.mi));
    try std.testing.expectEqual(@as(u32, 0x22222222), std.mem.readInt(u32, imem.rsp.imem[0..4], .big));
    try std.testing.expectEqual(@as(u32, 0), imem.rsp.status() & 0xC);
    try std.testing.expect(imem.rsp.halted);
    m.rsp.dmem[0] = 9;
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x04, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 8), m.rsp.readReg(0x04).?);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x0C, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u8, 9), m.rdram[0]);

    var rows = try fresh();
    defer rows.deinit();
    @memset(rows.rdram[0..8], 0xAA);
    @memset(rows.rdram[16..24], 0xBB);
    try std.testing.expectEqual(Write.ok, rows.rsp.writeReg(0x00, 0, rows.rdram, &rows.mi));
    try std.testing.expectEqual(Write.ok, rows.rsp.writeReg(0x04, 0, rows.rdram, &rows.mi));
    try std.testing.expectEqual(Write.ok, rows.rsp.writeReg(0x08, 0x00801000, rows.rdram, &rows.mi));
    try std.testing.expect(rows.rsp.dmem[0] == 0xAA and rows.rsp.dmem[7] == 0xAA);
    try std.testing.expect(rows.rsp.dmem[8] == 0xBB and rows.rsp.dmem[15] == 0xBB);
    try std.testing.expectEqual(@as(u32, 16), rows.rsp.sp_addr);
    try std.testing.expectEqual(@as(u32, 24), rows.rsp.ram_addr);
    try std.testing.expectEqual(@as(u32, 0x00800FF8), rows.rsp.length);

    var bad = try fresh();
    defer bad.deinit();
    bad.rsp.dmem[0] = 0x5E;
    try std.testing.expectEqual(Write.ok, bad.rsp.writeReg(0x04, 0x400000, bad.rdram, &bad.mi));
    try std.testing.expectEqual(Write.denied, bad.rsp.writeReg(0x08, 0, bad.rdram, &bad.mi));
    try std.testing.expectEqual(@as(u8, 0x5E), bad.rsp.dmem[0]);
    try std.testing.expectEqual(@as(u32, 0), bad.rsp.ram_addr);
}

test "semaphore through the main processor and through mfc0" {
    var m = try fresh();
    defer m.deinit();
    switch (m.read(.physical, reg_base + 0x1C, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.TestUnexpectedResult,
    }
    switch (m.read(.physical, reg_base + 0x1C, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 1), value),
        .fault => return error.TestUnexpectedResult,
    }
    try std.testing.expect(m.write(.physical, reg_base + 0x1C, .word, 0) == null);
    // mfc0 r1, c7
    putWords(&m.rsp.imem, &.{0x40013800});
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x10, 1, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 1), m.rsp.run(m.rdram, &m.mi, 1));
    try std.testing.expectEqual(@as(u32, 0), m.rsp.r[1]);
    try std.testing.expectEqual(@as(u32, 1), m.rsp.sem);

    var broke = try fresh();
    defer broke.deinit();
    putWords(&broke.rsp.imem, &.{0x0000000D});
    try std.testing.expectEqual(Write.ok, broke.rsp.writeReg(0x10, (1 << 8) | 1, broke.rdram, &broke.mi));
    try std.testing.expectEqual(@as(u32, 1), broke.rsp.run(broke.rdram, &broke.mi, 4));
    try std.testing.expect(broke.rsp.halted and broke.rsp.broke);
    try std.testing.expect(broke.mi.pending & sp_pending != 0);
    try std.testing.expect(!broke.cpu.stopped);
    try std.testing.expect(!broke.rsp.stopped);

    var yielded = try fresh();
    defer yielded.deinit();
    yielded.rsp.dpc = &yielded.rdp;
    yielded.rdp.pipe_busy = true;
    yielded.rsp.signals = 2; // SIG1 = yield
    yielded.rsp.halted = false;
    putWords(&yielded.rsp.imem, &.{0x0000000D});
    try std.testing.expectEqual(@as(u32, 1), yielded.rsp.run(yielded.rdram, &yielded.mi, 1));
    try std.testing.expect(yielded.rdp.pipe_busy);
    try std.testing.expect(yielded.mi.pending & mi_mod.Mi.dp_bit == 0);

    // Yield with leftover SIG2 must still leave the display interrupt alone.
    var yield_both = try fresh();
    defer yield_both.deinit();
    yield_both.rsp.dpc = &yield_both.rdp;
    yield_both.rdp.dp_late = true;
    yield_both.rsp.signals = 2 | 4;
    yield_both.rsp.halted = false;
    putWords(&yield_both.rsp.imem, &.{0x0000000D});
    try std.testing.expectEqual(@as(u32, 1), yield_both.rsp.run(yield_both.rdram, &yield_both.mi, 1));
    try std.testing.expect(yield_both.rdp.dp_late);
    try std.testing.expect(yield_both.mi.pending & mi_mod.Mi.dp_bit == 0);

    // Audio (or any) task-done must not retire a yielded frame's pipe_busy as a display interrupt.
    var audio_over_yield = try fresh();
    defer audio_over_yield.deinit();
    audio_over_yield.rsp.dpc = &audio_over_yield.rdp;
    audio_over_yield.rdp.pipe_busy = true;
    audio_over_yield.rsp.signals = 4;
    audio_over_yield.rsp.halted = false;
    putWords(&audio_over_yield.rsp.imem, &.{0x0000000D});
    try std.testing.expectEqual(@as(u32, 1), audio_over_yield.rsp.run(audio_over_yield.rdram, &audio_over_yield.mi, 1));
    try std.testing.expect(audio_over_yield.rdp.pipe_busy);
    try std.testing.expect(audio_over_yield.mi.pending & mi_mod.Mi.dp_bit == 0);

    var done = try fresh();
    defer done.deinit();
    done.rsp.dpc = &done.rdp;
    done.rdp.dp_late = true;
    done.rsp.signals = 4;
    done.rsp.halted = false;
    putWords(&done.rsp.imem, &.{0x0000000D});
    try std.testing.expectEqual(@as(u32, 1), done.rsp.run(done.rdram, &done.mi, 1));
    try std.testing.expect(!done.rdp.dp_late);
    try std.testing.expect(done.mi.pending & mi_mod.Mi.dp_bit != 0);

    var step = try fresh();
    defer step.deinit();
    putWords(&step.rsp.imem, &.{ 0x24210001, 0x24210001, 0x24210001, 0x24210001 });
    try std.testing.expectEqual(Write.ok, step.rsp.writeReg(0x10, (1 << 6) | 1, step.rdram, &step.mi));
    try std.testing.expectEqual(@as(u32, 1), step.rsp.run(step.rdram, &step.mi, 4));
    try std.testing.expectEqual(@as(u32, 1), step.rsp.r[1]);
    try std.testing.expect(step.rsp.halted);
    try std.testing.expectEqual(Write.ok, step.rsp.writeReg(0x10, 1 << 10, step.rdram, &step.mi));
    try std.testing.expect(step.rsp.status() & (1 << 7) != 0);
    try std.testing.expectEqual(Write.ok, step.rsp.writeReg(0x10, (1 << 10) | (1 << 9), step.rdram, &step.mi));
    try std.testing.expect(step.rsp.status() & (1 << 7) != 0);
}

test "four main instructions retire four scalar instructions" {
    var m = try fresh();
    defer m.deinit();
    const addi: u32 = 0x24210001;
    putWords(&m.rsp.imem, &.{ addi, addi, addi, addi });
    try std.testing.expect(m.write(.physical, reg_base + 0x10, .word, 1) == null);
    m.cpu.pc = 0x80000000;
    m.cpu.run(&m, 4);
    try std.testing.expectEqual(@as(u32, 4), m.rsp.r[1]);
    try std.testing.expectEqual(@as(u64, 4), m.cpu.cop0.count);
    try std.testing.expect(!m.cpu.stopped);
}

test "the main processor sees both memories and a running program counter stops" {
    var m = try fresh();
    defer m.deinit();
    try std.testing.expect(m.write(.physical, dmem_base, .word, 0x11223344) == null);
    switch (m.read(.physical, dmem_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x11223344), value),
        .fault => return error.TestUnexpectedResult,
    }
    try std.testing.expect(m.write(.physical, imem_base, .byte, 0xAB) == null);
    switch (m.read(.physical, imem_base, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xAB), value),
        .fault => return error.TestUnexpectedResult,
    }
    const past = m.read(.physical, imem_base + bank_bytes, .word);
    try std.testing.expect(past == .fault and past.fault.kind == .unmapped);
    const half = m.read(.physical, reg_base + 0x10, .half);
    try std.testing.expect(half == .fault and half.fault.kind == .unmapped);
    switch (m.read(.physical, bus.unmapped_pin, .word)) {
        .fault => |fault| try std.testing.expectEqual(bus.Fault.Kind.unmapped, fault.kind),
        .value => return error.TestUnexpectedResult,
    }

    m.cpu.r[1] = 0xFFFFFFFFA4000000;
    m.cpu.pc = 0x80001000;
    std.mem.writeInt(u32, m.rdram[0x1000..][0..4], 0x8C220000, .big); // lw r2, 0(r1)
    m.cpu.run(&m, 1);
    try std.testing.expectEqual(@as(u64, 0x11223344), m.cpu.r[2]);

    var running = try fresh();
    defer running.deinit();
    running.rsp.halted = false;
    running.rsp.pc = 0x10;
    const fault = running.write(.physical, pc_base, .word, 0x40);
    try std.testing.expect(fault != null and fault.?.kind == .denied);
    try std.testing.expect(running.cpu.stopped);
    try std.testing.expectEqual(@as(u32, 0x10), running.rsp.pc);
    switch (running.read(.physical, pc_base, .word)) {
        .fault => |denied| try std.testing.expectEqual(bus.Fault.Kind.denied, denied.kind),
        .value => return error.TestUnexpectedResult,
    }

    var halted = try fresh();
    defer halted.deinit();
    halted.rsp.delay = .{ .word = 1, .target = 4, .nullify = false };
    try std.testing.expect(halted.write(.physical, pc_base, .word, 0x23) == null);
    try std.testing.expectEqual(@as(u32, 0x20), halted.rsp.pc);
    try std.testing.expect(halted.rsp.delay == null);
    switch (halted.read(.physical, pc_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x20), value),
        .fault => return error.TestUnexpectedResult,
    }
}

fn putLanes(dmem: []u8, at: usize, lanes: [8]u16) void {
    for (lanes, 0..) |lane, index| {
        std.mem.writeInt(u16, dmem[at + index * 2 ..][0..2], lane, .big);
    }
}

test "vector add fixture stores the pinned sum" {
    var m = try fresh();
    defer m.deinit();
    putLanes(&m.rsp.dmem, 0, .{ 1, 2, 3, 4, 5, 6, 7, 8 });
    putLanes(&m.rsp.dmem, 16, .{ 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17 });
    // lqv v0, 0(r0); lqv v1, 16(r0); vadd v2, v0, v1; sqv v2, 32(r0); break
    putWords(&m.rsp.imem, &.{ 0xC8002000, 0xC8012001, 0x4A010090, 0xE8022002, 0x0000000D });
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x10, 1, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 5), m.rsp.run(m.rdram, &m.mi, 5));
    try std.testing.expect(m.rsp.halted and m.rsp.broke);
    const sum = [_]u16{ 0x11, 0x13, 0x15, 0x17, 0x19, 0x1B, 0x1D, 0x1F };
    for (sum, 0..) |lane, index| {
        const got = std.mem.readInt(u16, m.rsp.dmem[32 + index * 2 ..][0..2], .big);
        try std.testing.expectEqual(lane, got);
    }

    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0, m.rdram, &m.mi));
    m.rsp.writePc(0);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x10, 1 | 4, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u32, 5), m.rsp.run(m.rdram, &m.mi, 5));
    for (sum, 0..) |lane, index| {
        const got = std.mem.readInt(u16, m.rsp.dmem[32 + index * 2 ..][0..2], .big);
        try std.testing.expectEqual(lane, got);
    }
}

test "fractional multiply, broadcast, and a one-lane move" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[0].lane[0] = 0x4000;
    m.rsp.vu.v[1].lane[0] = 0x4000;
    // vmulf v2, v0, v1
    putWords(&m.rsp.imem, &.{0x4A010080});
    m.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 1), m.rsp.run(m.rdram, &m.mi, 1));
    try std.testing.expectEqual(@as(u16, 0x2000), m.rsp.vu.v[2].lane[0]);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.vu.v[0].lane[0] = 0x8000;
    m.rsp.vu.v[1].lane[0] = 0x8000;
    try std.testing.expectEqual(@as(u32, 1), m.rsp.run(m.rdram, &m.mi, 1));
    try std.testing.expectEqual(@as(u16, 0x7FFF), m.rsp.vu.v[2].lane[0]);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.vu.v[0].lane = @splat(1);
    m.rsp.vu.v[1].lane = .{ 5, 9, 9, 9, 9, 9, 9, 9 };
    // vadd v2, v0, v1[0]
    putWords(&m.rsp.imem, &.{0x4B010090});
    try std.testing.expectEqual(@as(u32, 1), m.rsp.run(m.rdram, &m.mi, 1));
    try std.testing.expectEqual([8]u16{ 6, 6, 6, 6, 6, 6, 6, 6 }, m.rsp.vu.v[2].lane);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.vu.v[2].lane = @splat(0x1111);
    m.rsp.vu.v[1].lane = .{ 0x2222, 0x2222, 0x2222, 0xABCD, 0x2222, 0x2222, 0x2222, 0x2222 };
    // vmov v2[3], v1[3]
    putWords(&m.rsp.imem, &.{0x4A0118B3});
    try std.testing.expectEqual(@as(u32, 1), m.rsp.run(m.rdram, &m.mi, 1));
    try std.testing.expectEqual(@as(u16, 0xABCD), m.rsp.vu.v[2].lane[3]);
    try std.testing.expectEqual(@as(u16, 0x1111), m.rsp.vu.v[2].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x1111), m.rsp.vu.v[2].lane[4]);
}

fn encR(rs_: u32, rt_: u32, rd_: u32, sa: u32, funct: u32) u32 {
    return (rs_ << 21) | (rt_ << 16) | (rd_ << 11) | (sa << 6) | funct;
}

fn encI(op: u32, rs_: u32, rt_: u32, imm: u32) u32 {
    return (op << 26) | (rs_ << 21) | (rt_ << 16) | (imm & 0xFFFF);
}

fn runRsp(m: *machine_mod.Machine, words: []const u32) u32 {
    putWords(&m.rsp.imem, words);
    m.rsp.halted = false;
    return m.rsp.run(m.rdram, &m.mi, @intCast(words.len));
}

test "multiply, divide, and a shift with rs set" {
    const first = try pinProduct();
    const second = try pinProduct();
    try std.testing.expectEqual(first.lo, second.lo);
    try std.testing.expectEqual(first.hi, second.hi);
    try std.testing.expectEqual(@as(u32, 0xFFFFFFEB), first.lo);
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), first.hi);
}

const ProductPin = struct { lo: u32, hi: u32 };

fn pinProduct() !ProductPin {
    var m = try fresh();
    defer m.deinit();
    m.rsp.r[1] = 7;
    m.rsp.r[2] = @bitCast(@as(i32, -3));
    // mult r1, r2; mflo r3; mfhi r4
    try std.testing.expectEqual(@as(u32, 3), runRsp(&m, &.{ encR(1, 2, 0, 0, 0x18), encR(0, 0, 3, 0, 0x12), encR(0, 0, 4, 0, 0x10) }));
    try std.testing.expectEqual(@as(u32, 0xFFFFFFEB), m.rsp.r[3]);
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), m.rsp.r[4]);
    try std.testing.expect(!m.rsp.stopped);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[1] = 0x80000000;
    m.rsp.r[2] = 2;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encR(1, 2, 0, 0, 0x19)}));
    try std.testing.expectEqual(@as(u32, 0), m.rsp.lo);
    try std.testing.expectEqual(@as(u32, 1), m.rsp.hi);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[1] = 20;
    m.rsp.r[2] = 3;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encR(1, 2, 0, 0, 0x1A)}));
    try std.testing.expectEqual(@as(u32, 6), m.rsp.lo);
    try std.testing.expectEqual(@as(u32, 2), m.rsp.hi);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[1] = 0xFFFFFFFF;
    m.rsp.r[2] = 0;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encR(1, 2, 0, 0, 0x1A)}));
    try std.testing.expectEqual(@as(u32, 1), m.rsp.lo);
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), m.rsp.hi);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[1] = 5;
    m.rsp.r[2] = 0;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encR(1, 2, 0, 0, 0x1B)}));
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), m.rsp.lo);
    try std.testing.expectEqual(@as(u32, 5), m.rsp.hi);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[1] = 0x80000000;
    m.rsp.r[2] = 0xFFFFFFFF;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encR(1, 2, 0, 0, 0x1A)}));
    try std.testing.expectEqual(@as(u32, 0x80000000), m.rsp.lo);
    try std.testing.expectEqual(@as(u32, 0), m.rsp.hi);

    m.rsp.pc = 0;
    m.rsp.halted = false;
    m.rsp.r[2] = 1;
    // sll r3, r2, 4 with rs = 1, then the same shift with rs = 0
    try std.testing.expectEqual(@as(u32, 2), runRsp(&m, &.{ encR(1, 2, 3, 4, 0), encR(0, 2, 4, 4, 0) }));
    try std.testing.expectEqual(@as(u32, 16), m.rsp.r[3]);
    try std.testing.expectEqual(@as(u32, 16), m.rsp.r[4]);
    try std.testing.expect(!m.rsp.stopped);

    const sum = try runSum();
    try std.testing.expectEqual(@as(u32, 5), sum);
    return .{ .lo = 0xFFFFFFEB, .hi = 0xFFFFFFFF };
}

test "a likely branch skips a slot that would stop" {
    var taken = try fresh();
    defer taken.deinit();
    // beql r0, r0, +1; ori r2, r0, 7; break
    try std.testing.expectEqual(@as(u32, 3), runRsp(&taken, &.{ encI(0x14, 0, 0, 1), encI(0x0D, 0, 2, 7), 0x0000000D }));
    try std.testing.expectEqual(@as(u32, 7), taken.rsp.r[2]);
    try std.testing.expect(taken.rsp.halted and taken.rsp.broke);
    try std.testing.expect(!taken.rsp.stopped);

    var skipped = try fresh();
    defer skipped.deinit();
    skipped.rsp.r[1] = 1;
    skipped.rsp.r[5] = 2;
    // beql r1, r5, +1; beq r0, r0, 0; ori r2, r0, 9; break
    try std.testing.expectEqual(@as(u32, 4), runRsp(&skipped, &.{ encI(0x14, 1, 5, 1), encI(4, 0, 0, 0), encI(0x0D, 0, 2, 9), 0x0000000D }));
    try std.testing.expectEqual(@as(u32, 9), skipped.rsp.r[2]);
    try std.testing.expect(!skipped.rsp.stopped);
    try std.testing.expect(skipped.rsp.halted and skipped.rsp.broke);

    var link = try fresh();
    defer link.deinit();
    link.rsp.r[1] = 1;
    // bltzall r1, +1; beq r0, r0, 0; ori r2, r0, 4; break
    try std.testing.expectEqual(@as(u32, 4), runRsp(&link, &.{ encI(1, 1, 0x12, 1), encI(4, 0, 0, 0), encI(0x0D, 0, 2, 4), 0x0000000D }));
    try std.testing.expectEqual(@as(u32, 4), link.rsp.r[2]);
    try std.testing.expectEqual(@as(u32, 8), link.rsp.r[31]);
    try std.testing.expect(!link.rsp.stopped);
}

test "two partial loads assemble a word" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.dmem[0] = 0xAA;
    m.rsp.dmem[1] = 0x11;
    m.rsp.dmem[2] = 0x22;
    m.rsp.dmem[3] = 0x33;
    m.rsp.dmem[4] = 0x44;
    m.rsp.dmem[5] = 0xBB;
    // lwl r2, 1(r0); lwr r2, 4(r0)
    try std.testing.expectEqual(@as(u32, 2), runRsp(&m, &.{ encI(0x22, 0, 2, 1), encI(0x26, 0, 2, 4) }));
    try std.testing.expectEqual(@as(u32, 0x11223344), m.rsp.r[2]);
    try std.testing.expect(!m.rsp.stopped);

    var again = try fresh();
    defer again.deinit();
    again.rsp.dmem[0] = 0xAA;
    again.rsp.dmem[1] = 0x11;
    again.rsp.dmem[2] = 0x22;
    again.rsp.dmem[3] = 0x33;
    again.rsp.dmem[4] = 0x44;
    again.rsp.dmem[5] = 0xBB;
    try std.testing.expectEqual(@as(u32, 2), runRsp(&again, &.{ encI(0x22, 0, 2, 1), encI(0x26, 0, 2, 4) }));
    try std.testing.expectEqual(m.rsp.r[2], again.rsp.r[2]);

    var stored = try fresh();
    defer stored.deinit();
    std.mem.writeInt(u32, stored.rsp.dmem[0..4], 0x01020304, .big);
    stored.rsp.dmem[4] = 0x55;
    stored.rsp.r[2] = 0xAABBCCDD;
    // swl r2, 1(r0)
    try std.testing.expectEqual(@as(u32, 1), runRsp(&stored, &.{encI(0x2A, 0, 2, 1)}));
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0xAA, 0xBB, 0xCC }, stored.rsp.dmem[0..4]);
    try std.testing.expectEqual(@as(u8, 0x55), stored.rsp.dmem[4]);

    var mis = try fresh();
    defer mis.deinit();
    mis.rsp.dmem[0] = 0x11;
    mis.rsp.dmem[1] = 0x22;
    mis.rsp.dmem[2] = 0x33;
    mis.rsp.dmem[3] = 0x44;
    mis.rsp.dmem[4] = 0x55;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&mis, &.{0x8C010001}));
    try std.testing.expectEqual(@as(u32, 0x22334455), mis.rsp.r[1]);
}

fn vuWord(funct: u32, element: u32, vt: u32, vs: u32, vd: u32) u32 {
    return (0x12 << 26) | (1 << 25) | ((element & 15) << 21) | ((vt & 31) << 16) | ((vs & 31) << 11) | ((vd & 31) << 6) | (funct & 63);
}

test "six vector opcodes pack one eight-lane result" {
    var m = try fresh();
    defer m.deinit();
    var gpr: [32]u32 = @splat(0);
    m.rsp.vu.v[8].lane = .{ 1, 2, 3, 4, 5, 6, 7, 8 };
    m.rsp.vu.v[9].lane = .{ 1, 0, 3, 0, 5, 0, 7, 0 };
    const run = struct {
        fn go(machine: *machine_mod.Machine, regs: *[32]u32, word: u32) !void {
            try std.testing.expect(!machine.rsp.vu.exec(&machine.rsp.dmem, regs, word));
        }
    }.go;
    try run(&m, &gpr, vuWord(0x28, 0, 9, 8, 2));
    try run(&m, &gpr, vuWord(0x2C, 0, 8, 2, 4));
    try run(&m, &gpr, vuWord(0x10, 0, 4, 4, 5));
    try run(&m, &gpr, vuWord(0x33, 9, 5, 0, 5));
    try run(&m, &gpr, vuWord(0x21, 0, 5, 5, 0));
    try run(&m, &gpr, vuWord(0x27, 0, 9, 5, 7));
    const lanes = [_]u16{ 4, 4, 0, 8, 0, 12, 0, 16 };
    try std.testing.expectEqualSlices(u16, &lanes, &m.rsp.vu.v[7].lane);

    var stopped = try fresh();
    defer stopped.deinit();
    var idle: [32]u32 = @splat(0);
    try std.testing.expect(stopped.rsp.vu.exec(&stopped.rsp.dmem, &idle, vuWord(0x12, 0, 0, 0, 1)));
    try std.testing.expectEqual(@as(u16, 0), stopped.rsp.vu.v[1].lane[0]);
}

fn lwc(kind: u32, vt: u32, element: u32, imm: u32) u32 {
    return (0x32 << 26) | ((vt & 31) << 16) | ((kind & 31) << 11) | ((element & 15) << 7) | (imm & 0x7F);
}

fn swc(kind: u32, vt: u32, element: u32, imm: u32) u32 {
    return (0x3A << 26) | ((vt & 31) << 16) | ((kind & 31) << 11) | ((element & 15) << 7) | (imm & 0x7F);
}

fn cop2(which: u32, dest: u32, vs: u32, element: u32) u32 {
    return (0x12 << 26) | ((which & 31) << 21) | ((dest & 31) << 16) | ((vs & 31) << 11) | ((element & 15) << 7);
}

fn runVu(m: *machine_mod.Machine, gpr: *[32]u32, word: u32) !void {
    try std.testing.expect(!m.rsp.vu.exec(&m.rsp.dmem, gpr, word));
}

test "a byte load fills the high half of lane 0" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.dmem[0] = 0xAB;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, lwc(0, 1, 0, 0));
    try std.testing.expectEqual(@as(u16, 0xAB00), m.rsp.vu.v[1].lane[0]);
}

test "a half load fills lane 0" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.dmem[0] = 0x12;
    m.rsp.dmem[1] = 0x34;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, lwc(1, 1, 0, 0));
    try std.testing.expectEqual(@as(u16, 0x1234), m.rsp.vu.v[1].lane[0]);
}

test "a long load fills two lanes" {
    var m = try fresh();
    defer m.deinit();
    const bytes = [_]u8{ 0x11, 0x22, 0x33, 0x44 };
    @memcpy(m.rsp.dmem[0..4], &bytes);
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, lwc(2, 1, 0, 0));
    try std.testing.expectEqual(@as(u16, 0x1122), m.rsp.vu.v[1].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x3344), m.rsp.vu.v[1].lane[1]);
}

test "a double load fills four lanes" {
    var m = try fresh();
    defer m.deinit();
    const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
    @memcpy(m.rsp.dmem[0..8], &bytes);
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, lwc(3, 1, 0, 0));
    try std.testing.expectEqual(@as(u16, 0x0102), m.rsp.vu.v[1].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x0708), m.rsp.vu.v[1].lane[3]);
}

test "a quad load fills eight lanes" {
    var m = try fresh();
    defer m.deinit();
    for (0..16) |index| m.rsp.dmem[index] = @intCast(index + 1);
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, lwc(4, 1, 0, 0));
    try std.testing.expectEqual(@as(u16, 0x0102), m.rsp.vu.v[1].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x0F10), m.rsp.vu.v[1].lane[7]);
    var again = try fresh();
    defer again.deinit();
    for (0..16) |index| again.rsp.dmem[index] = @intCast(index + 1);
    var regs: [32]u32 = @splat(0);
    try runVu(&again, &regs, lwc(4, 1, 0, 0));
    try std.testing.expectEqualSlices(u16, &m.rsp.vu.v[1].lane, &again.rsp.vu.v[1].lane);
}

test "a quad store writes the eight lanes" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane = .{ 0x0102, 0x0304, 0x0506, 0x0708, 0x090A, 0x0B0C, 0x0D0E, 0x0F10 };
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, swc(4, 1, 0, 0));
    try std.testing.expectEqual(@as(u8, 0x01), m.rsp.dmem[0]);
    try std.testing.expectEqual(@as(u8, 0x10), m.rsp.dmem[15]);
}

test "a byte store writes the high half of lane 0" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane[0] = 0xAB00;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, swc(0, 1, 0, 0));
    try std.testing.expectEqual(@as(u8, 0xAB), m.rsp.dmem[0]);
}

test "a half store writes lane 0" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane[0] = 0x1234;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, swc(1, 1, 0, 0));
    try std.testing.expectEqual(@as(u8, 0x12), m.rsp.dmem[0]);
    try std.testing.expectEqual(@as(u8, 0x34), m.rsp.dmem[1]);
}

test "a vector no-op leaves the lane" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane[0] = 0x1111;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, vuWord(0x37, 0, 0, 0, 1));
    try std.testing.expectEqual(@as(u16, 0x1111), m.rsp.vu.v[1].lane[0]);
}

test "a move from the vector sign-extends the lane" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[2].lane[0] = 0xFF80;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, cop2(0, 1, 2, 0));
    try std.testing.expectEqual(@as(u32, 0xFFFFFF80), gpr[1]);
}

test "a move to the vector writes lane 0" {
    var m = try fresh();
    defer m.deinit();
    var gpr: [32]u32 = @splat(0);
    gpr[1] = 0x1234;
    try runVu(&m, &gpr, cop2(4, 1, 2, 0));
    try std.testing.expectEqual(@as(u16, 0x1234), m.rsp.vu.v[2].lane[0]);
}

test "control flags pack and unpack one halfword" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.vcol[0] = 1;
    m.rsp.vu.vcoh[1] = 1;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, cop2(2, 1, 0, 0));
    try std.testing.expectEqual(@as(u32, 0x201), gpr[1]);

    var put = try fresh();
    defer put.deinit();
    var regs: [32]u32 = @splat(0);
    regs[1] = 0x0101;
    try runVu(&put, &regs, cop2(6, 1, 1, 0));
    try std.testing.expectEqual(@as(u16, 1), put.rsp.vu.vccl[0]);
    try std.testing.expectEqual(@as(u16, 1), put.rsp.vu.vcch[0]);
    try std.testing.expectEqual(@as(u16, 0), put.rsp.vu.vccl[1]);
}

test "reciprocal of one is the pinned lane" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane[0] = 1;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, vuWord(0x30, 0, 1, 0, 2));
    try std.testing.expectEqual(@as(u16, 0xC000), m.rsp.vu.v[2].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x7FFF), m.rsp.vu.divout);
    try runVu(&m, &gpr, vuWord(0x32, 0, 1, 1, 3));
    try std.testing.expectEqual(@as(u16, 0x7FFF), m.rsp.vu.v[3].lane[1]);
}

test "reciprocal square root of one is the pinned lane" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.vu.v[1].lane[0] = 1;
    var gpr: [32]u32 = @splat(0);
    try runVu(&m, &gpr, vuWord(0x34, 0, 1, 0, 2));
    try std.testing.expectEqual(@as(u16, 0xC000), m.rsp.vu.v[2].lane[0]);
    try std.testing.expectEqual(@as(u16, 0x7FFF), m.rsp.vu.divout);
}

test "a skipped dma row leaves the gap" {
    var m = try fresh();
    defer m.deinit();
    @memset(m.rsp.dmem[0..8], 0x11);
    @memset(m.rsp.dmem[8..16], 0x22);
    @memset(m.rdram[8..16], 0x5E);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x04, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x0C, 0x00801000, m.rdram, &m.mi));
    try std.testing.expect(std.mem.allEqual(u8, m.rdram[0..8], 0x11));
    try std.testing.expect(std.mem.allEqual(u8, m.rdram[8..16], 0x5E));
    try std.testing.expect(std.mem.allEqual(u8, m.rdram[16..24], 0x22));
}

test "a dma row wraps inside data memory" {
    var m = try fresh();
    defer m.deinit();
    for (0..16) |index| m.rdram[index] = @intCast(index + 1);
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x00, 0xFF8, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x04, 0, m.rdram, &m.mi));
    try std.testing.expectEqual(Write.ok, m.rsp.writeReg(0x08, 8, m.rdram, &m.mi));
    try std.testing.expectEqual(@as(u8, 1), m.rsp.dmem[0xFF8]);
    try std.testing.expectEqual(@as(u8, 8), m.rsp.dmem[0xFFF]);
    try std.testing.expectEqual(@as(u8, 9), m.rsp.dmem[0]);
    try std.testing.expectEqual(@as(u8, 16), m.rsp.dmem[7]);
}

test "a link register is the instruction after the delay slot" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.r[1] = 0x20;
    const words = [_]u32{
        encR(1, 0, 31, 0, 9),
        encI(8, 0, 2, 7),
        0,
        0,
        0,
        0,
        0,
        0,
        0x0000000D,
    };
    _ = runRsp(&m, &words);
    try std.testing.expectEqual(@as(u32, 8), m.rsp.r[31]);
    try std.testing.expectEqual(@as(u32, 7), m.rsp.r[2]);
    try std.testing.expect(m.rsp.halted);
    try std.testing.expect(!m.rsp.stopped);
}

test "a signed half load sign-extends" {
    var m = try fresh();
    defer m.deinit();
    m.rsp.dmem[0] = 0xFF;
    m.rsp.dmem[1] = 0x80;
    try std.testing.expectEqual(@as(u32, 1), runRsp(&m, &.{encI(0x21, 0, 1, 0)}));
    try std.testing.expectEqual(@as(u32, 0xFFFFFF80), m.rsp.r[1]);
}
