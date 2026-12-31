const std = @import("std");
const bus = @import("../bus/bus.zig");
const cop0_mod = @import("cop0.zig");
const cop1_mod = @import("cop1.zig");
const tlb_mod = @import("tlb.zig");
const machine_mod = @import("../machine/machine.zig");
const Machine = machine_mod.Machine;

pub const Delay = struct {
    word: u32,
    at: u64,
    target: u64,
    execute: bool,
};

/// Steps the signal processor takes ahead of each main processor instruction. `Rsp.pullAhead` says why.
const rsp_lead: u32 = 16;

const Product = struct { hi: u64, lo: u64 };

const ExcInfo = struct {
    code: cop0_mod.Code,
    bad: ?u64 = null,
    ce: u2 = 0,
    /// Syscall saves the following instruction. A delay slot still saves the branch.
    skip: bool = false,
    /// Null selects the general vector.
    vector: ?u64 = null,
    /// Exception level is already set: keep EPC and still transfer.
    nested: bool = false,
};

const Flow = union(enum) {
    next,
    stop,
    branch: struct {
        target: u64,
        execute_slot: bool,
    },
    except: ExcInfo,
    transfer: u64,
};

const Outcome = enum { retired, consumed, stopped };

const Cond = enum { ge, geu, lt, ltu, eq, ne };
const IntWidth = enum { w32, w64 };
const ShiftKind = enum { sll, srl, sra };
const Extend = enum { s8, u8, s16, u16, s32, u32, u64 };

pub const Cpu = struct {
    r: [32]u64 = @splat(0),
    hi: u64 = 0,
    lo: u64 = 0,
    pc: u64 = 0,
    link: ?u32 = null,
    delay: ?Delay = null,
    count: u32 = 0,
    stopped: bool = false,
    cop0: cop0_mod.Cop0 = .{},
    cop1: cop1_mod.Cop1 = .{},
    tlb: tlb_mod.Tlb = .{},

    pub fn run(self: *Cpu, m: *Machine, count: u32) void {
        self.count = count;
        m.rsp.dpc = &m.rdp;
        defer m.rsp.dpc = null;
        while (self.count > 0 and !self.stopped) {
            switch (self.step(m)) {
                .retired => {
                    self.cop0.retire();
                    m.retireTimers();
                    self.count -= 1;
                    if (!m.rsp.halted and !self.stopped) {
                        switch (m.rsp.step(m.rdram, &m.mi)) {
                            .stop => self.stopped = true,
                            .retired, .idle => {},
                        }
                        m.mi.sync(&self.cop0);
                    }
                },
                .consumed => self.count -= 1,
                .stopped => {},
            }
        }
    }

    /// Run up to `limit` retired instructions and return how many retired.
    /// Returns early when an instruction changes the length of the field, so the caller sees the new scanline at once.
    /// The registers, memory, Count, Random, and interrupts match `run` called once per instruction.
    pub fn burst(self: *Cpu, m: *Machine, limit: u32) u32 {
        m.rsp.dpc = &m.rdp;
        defer m.rsp.dpc = null;
        var done: u32 = 0;
        const field = m.vi.vsync;
        while (done < limit and !self.stopped and m.vi.vsync == field) {
            if (m.rsp.halted and !self.cop0.interruptReady()) {
                const timer = self.cop0.untilTimer() - 1;
                const room: u32 = @intCast(@min(limit - done, timer, m.quietTimers()));
                const ran = self.quiet(m, room);
                self.cop0.retireMany(ran);
                m.retireQuiet(ran);
                done += ran;
                if (done == limit or self.stopped) return done;
            }
            if (!m.rsp.halted and !m.rsp.stopped and self.idling(m)) {
                done += self.idle(m, limit - done);
                continue;
            }
            const outcome = self.stepOnce(m);
            if (outcome == .stopped) return done;
            if (outcome == .retired) {
                done += 1;
                self.cop0.retire();
                m.retireTimers();
            }
            if (!m.rsp.halted and !self.stopped) {
                // One signal processor step belongs to the retired instruction. The others are the lead `pullAhead` describes.
                if (outcome == .retired and m.rsp.stopped) {
                    self.stopped = true;
                } else if (!m.rsp.pullAhead(m.rdram, &m.mi, &m.rdp, if (outcome == .retired) rsp_lead + 1 else rsp_lead)) self.stopped = true;
                m.mi.sync(&self.cop0);
            }
        }
        return done;
    }

    /// True in front of a branch to itself over a no-op, with no interrupt to take and more than one instruction before a timer.
    fn idling(self: *Cpu, m: *Machine) bool {
        if (self.delay != null or self.cop0.interruptReady() or !tlb_mod.inKernel(self.cop0.status)) return false;
        const branch = self.ramWord(m, self.pc) orelse return false;
        // beq r0, r0, -1
        if (branch != 0x1000FFFF or self.ramWord(m, self.pc +% 4) != 0) return false;
        return self.cop0.untilTimer() > 1 and m.quietTimers() > 0;
    }

    /// The main processor waits while the signal processor works. Each instruction of the wait is worth `rsp_lead + 1` steps, so the steps run together until one raises an interrupt, and the instructions are counted after. Returns the retired instructions.
    fn idle(self: *Cpu, m: *Machine, limit: u32) u32 {
        const group = rsp_lead + 1;
        const room: u32 = @intCast(@min(limit, self.cop0.untilTimer() - 1, m.quietTimers(), 1 << 20));
        const taken = m.rsp.pull(m.rdram, &m.mi, &m.rdp, room * group, true);
        const turns = std.math.divCeil(u32, taken, group) catch unreachable;
        // The interrupt is seen after the instruction whose steps raised it, so the rest of those steps still run.
        if (!m.rsp.pullAhead(m.rdram, &m.mi, &m.rdp, turns * group - taken)) self.stopped = true;
        self.cop0.retireMany(turns);
        m.retireQuiet(turns);
        m.mi.sync(&self.cop0);
        // An odd count ends between the branch and its slot.
        if (turns & 1 != 0) self.delay = .{ .word = 0, .at = self.pc +% 4, .target = self.pc, .execute = true };
        if (self.delay) |slot| self.pc = slot.at;
        return turns;
    }

    /// `step`, by way of `quiet` when the instruction allows it. The signal processor keeps the main processor to one instruction at a time, and `quiet` decodes a common one with less work.
    fn stepOnce(self: *Cpu, m: *Machine) Outcome {
        // `step` counts leaving a skipped slot on its own.
        const skipping = if (self.delay) |pending| !pending.execute else false;
        if (m.rsp.halted or skipping or self.cop0.interruptReady()) return self.step(m);
        const at = self.pc;
        if (self.quiet(m, 1) == 1) return .retired;
        if (self.stopped) return .stopped;
        // An exception moved the program counter. Otherwise nothing ran.
        if (self.pc != at) return .consumed;
        return self.step(m);
    }

    /// Up to `room` instructions that stay in RDRAM and the register files, including a TLB page that lands in RDRAM. No device, timer, or interrupt can change while this runs, so none is polled.
    /// Stops in front of the first instruction it does not own. `step` runs that one.
    fn quiet(self: *Cpu, m: *Machine, room: u32) u32 {
        if (!tlb_mod.inKernel(self.cop0.status)) return 0;
        const fpu = self.cop1Enabled();
        const fr = self.cop0.status & (1 << 26) != 0;
        const r = &self.r;
        r[0] = 0;
        var n: u32 = 0;
        var pc = self.pc;
        // The slot and whether it is in use stay apart. Clearing an optional this wide after every instruction costs more than most instructions.
        var slotted = self.delay != null;
        var slot: Delay = self.delay orelse undefined;
        if (slotted and slot.execute and isBranchOrJump(slot.word)) return 0;
        while (n < room) {
            var word: u32 = undefined;
            var next = pc +% 4;
            if (slotted) {
                if (!slot.execute) {
                    pc = slot.target;
                    slotted = false;
                    continue;
                }
                word = slot.word;
                next = slot.target;
            } else {
                word = self.ramWord(m, pc) orelse break;
            }
            const op = word >> 26;
            const a = r[rs(word)];
            const b = r[rt(word)];
            const extended = sext16(imm(word));
            var go: ?Jump = null;
            switch (op) {
                0 => {
                    const dest = rd(word);
                    const low_a: u32 = @truncate(a);
                    const low_b: u32 = @truncate(b);
                    switch (word & 0x3F) {
                        0x00 => r[dest] = sext32(low_b << sa(word)),
                        0x02 => r[dest] = sext32(low_b >> sa(word)),
                        0x03 => r[dest] = sext32(@bitCast(@as(i32, @bitCast(low_b)) >> sa(word))),
                        0x04 => r[dest] = sext32(low_b << @as(u5, @truncate(a))),
                        0x06 => r[dest] = sext32(low_b >> @as(u5, @truncate(a))),
                        0x08 => go = .{ .target = a },
                        0x09 => go = .{ .target = a, .link = dest },
                        0x10 => r[dest] = self.hi,
                        0x12 => r[dest] = self.lo,
                        0x18 => self.multiply32(a, b, true),
                        0x19 => self.multiply32(a, b, false),
                        0x21 => r[dest] = sext32(low_a +% low_b),
                        0x23 => r[dest] = sext32(low_a -% low_b),
                        0x24 => r[dest] = a & b,
                        0x25 => r[dest] = a | b,
                        0x26 => r[dest] = a ^ b,
                        0x27 => r[dest] = ~(a | b),
                        0x2A => r[dest] = @intFromBool(signedLess(a, b)),
                        0x2B => r[dest] = @intFromBool(a < b),
                        0x2D => r[dest] = a +% b,
                        else => {
                            if (!self.settled(m, word, &pc, next, &slot, &slotted, &n)) return n;
                            continue;
                        },
                    }
                    r[0] = 0;
                },
                2 => go = .{ .target = jumpTarget(pc, word) },
                3 => go = .{ .target = jumpTarget(pc, word), .link = 31 },
                4 => go = .when(pc, word, a == b, false),
                5 => go = .when(pc, word, a != b, false),
                6 => go = .when(pc, word, @as(i64, @bitCast(a)) <= 0, false),
                7 => go = .when(pc, word, @as(i64, @bitCast(a)) > 0, false),
                0x14 => go = .when(pc, word, a == b, true),
                0x15 => {
                    if (a != b) n += self.countUp(m, r, pc, word, room - n);
                    if (n == room) break;
                    go = .when(pc, word, a != b, true);
                },
                0x16 => go = .when(pc, word, @as(i64, @bitCast(a)) <= 0, true),
                0x17 => go = .when(pc, word, @as(i64, @bitCast(a)) > 0, true),
                0x09 => r[rt(word)] = sext32(@truncate(a +% extended)),
                0x0A => r[rt(word)] = @intFromBool(signedLess(a, extended)),
                0x0B => r[rt(word)] = @intFromBool(a < extended),
                0x0C => r[rt(word)] = a & imm(word),
                0x0D => r[rt(word)] = a | imm(word),
                0x0E => r[rt(word)] = a ^ imm(word),
                0x0F => r[rt(word)] = sext32(@as(u32, imm(word)) << 16),
                0x19 => r[rt(word)] = a +% extended,
                0x20 => r[rt(word)] = sext8((self.ramBytes(m, a +% extended, 1, false) orelse break)[0]),
                0x21 => r[rt(word)] = sext16(std.mem.readInt(u16, self.ramBytes(m, a +% extended, 2, false) orelse break, .big)),
                0x23 => r[rt(word)] = sext32(std.mem.readInt(u32, self.ramBytes(m, a +% extended, 4, false) orelse break, .big)),
                0x24 => r[rt(word)] = (self.ramBytes(m, a +% extended, 1, false) orelse break)[0],
                0x25 => r[rt(word)] = std.mem.readInt(u16, self.ramBytes(m, a +% extended, 2, false) orelse break, .big),
                0x27 => r[rt(word)] = std.mem.readInt(u32, self.ramBytes(m, a +% extended, 4, false) orelse break, .big),
                0x37 => r[rt(word)] = std.mem.readInt(u64, self.ramBytes(m, a +% extended, 8, false) orelse break, .big),
                0x28 => {
                    (self.ramBytes(m, a +% extended, 1, true) orelse break)[0] = @truncate(b);
                    self.link = null;
                },
                0x29 => {
                    std.mem.writeInt(u16, self.ramBytes(m, a +% extended, 2, true) orelse break, @truncate(b), .big);
                    self.link = null;
                },
                0x2B => {
                    std.mem.writeInt(u32, self.ramBytes(m, a +% extended, 4, true) orelse break, @truncate(b), .big);
                    self.link = null;
                },
                0x3F => {
                    std.mem.writeInt(u64, self.ramBytes(m, a +% extended, 8, true) orelse break, b, .big);
                    self.link = null;
                },
                // Coprocessor 0 can read Count or unmask an interrupt.
                0x10 => break,
                0x2F => {},
                0x11 => {
                    if (!fpu) break;
                    switch (self.cop1.exec(fr, word, b)) {
                        .next => {},
                        .gpr => |value| r[rt(word)] = value,
                        .branch => |taken| go = .when(pc, word, taken.taken, taken.likely),
                        .ri, .fpe => |_, tag| {
                            self.pc = pc;
                            self.delay = null;
                            _ = self.enter(pc, next, slotted, .{ .code = if (tag == .ri) .ri else .fpe });
                            return n;
                        },
                    }
                },
                0x31 => {
                    if (!fpu) break;
                    self.cop1.write32(fr, rt(word), std.mem.readInt(u32, self.ramBytes(m, a +% extended, 4, false) orelse break, .big));
                },
                0x35 => {
                    if (!fpu) break;
                    self.cop1.write64(fr, rt(word), std.mem.readInt(u64, self.ramBytes(m, a +% extended, 8, false) orelse break, .big));
                },
                0x39 => {
                    if (!fpu) break;
                    std.mem.writeInt(u32, self.ramBytes(m, a +% extended, 4, true) orelse break, self.cop1.bits32(fr, rt(word)), .big);
                    self.link = null;
                },
                0x3D => {
                    if (!fpu) break;
                    std.mem.writeInt(u64, self.ramBytes(m, a +% extended, 8, true) orelse break, self.cop1.bits64(fr, rt(word)), .big);
                    self.link = null;
                },
                // A partial or linked access. The aligned word it touches has to be in RDRAM.
                0x1A, 0x1B, 0x22, 0x26, 0x2A, 0x2C, 0x2D, 0x2E, 0x30, 0x34, 0x38, 0x3C => {
                    if (self.ramBytes(m, (a +% extended) & ~@as(u64, 7), 8, false) == null) break;
                    if (!self.settled(m, word, &pc, next, &slot, &slotted, &n)) return n;
                    continue;
                },
                else => {
                    if (!self.settled(m, word, &pc, next, &slot, &slotted, &n)) return n;
                    continue;
                },
            }
            if (go) |jump_to| {
                // A branch in a delay slot never gets here. The slot is checked when the branch is taken.
                const slot_at = pc +% 4;
                const slot_word = self.ramWord(m, slot_at) orelse break;
                if (jump_to.execute_slot and isBranchOrJump(slot_word)) break;
                if (jump_to.link != 0) r[jump_to.link] = pc +% 8;
                if (jump_to.target == pc and slot_word == 0 and jump_to.link == 0 and room - n >= 2) {
                    // A branch to itself over a no-op waits for an interrupt. None can arrive before `room` runs out.
                    n += (room - n) & ~@as(u32, 1);
                    continue;
                }
                slot = .{ .word = if (jump_to.execute_slot) slot_word else 0, .at = slot_at, .target = jump_to.target, .execute = jump_to.execute_slot };
                slotted = true;
                pc = slot_at;
                n += 1;
                continue;
            }
            r[0] = 0;
            slotted = false;
            pc = next;
            n += 1;
        }
        self.pc = pc;
        self.delay = if (slotted) slot else null;
        return n;
    }

    /// Hand one instruction of a quiet run to `execute` and take the registers back. False ends the run: the instruction raised or stopped.
    fn settled(self: *Cpu, m: *Machine, word: u32, pc: *u64, next: u64, slot: *Delay, slotted: *bool, n: *u32) bool {
        const in_slot = slotted.*;
        self.pc = pc.*;
        self.delay = null;
        if (self.execute(m, word, pc.*, next, in_slot) != .retired) return false;
        n.* += 1;
        if (self.stopped) return false;
        pc.* = self.pc;
        slotted.* = self.delay != null;
        const pending = self.delay orelse return true;
        slot.* = pending;
        return !(pending.execute and isBranchOrJump(pending.word));
    }

    fn step(self: *Cpu, m: *Machine) Outcome {
        if (self.cop0.interruptReady()) {
            if (self.delay) |pending| {
                return self.enter(pending.at, pending.target, true, .{ .code = .int });
            }
            return self.enter(self.pc, self.pc +% 4, false, .{ .code = .int });
        }
        if (self.delay) |pending| {
            self.delay = null;
            if (!pending.execute) {
                self.pc = pending.target;
                return .consumed;
            }
            if (isBranchOrJump(pending.word)) {
                self.stopAt(pending.at);
                return .stopped;
            }
            return self.execute(m, pending.word, pending.at, pending.target, true);
        }
        switch (self.fetchWord(m, self.pc)) {
            .word => |word| return self.execute(m, word, self.pc, self.pc +% 4, false),
            .flow => |flow| return self.apply(flow, self.pc, self.pc +% 4, false),
        }
    }

    fn execute(self: *Cpu, m: *Machine, word: u32, at: u64, next_pc: u64, in_slot: bool) Outcome {
        switch (self.issue(m, word, at)) {
            .next => {
                self.pc = next_pc;
                return .retired;
            },
            .stop => {
                self.stopAt(at);
                return .stopped;
            },
            .branch => |taken| return self.arm(m, at, taken),
            .except => |info| return self.enter(at, next_pc, in_slot, info),
            .transfer => |dest| {
                self.link = null;
                self.pc = dest;
                return .retired;
            },
        }
    }

    fn arm(self: *Cpu, m: *Machine, at: u64, taken: @FieldType(Flow, "branch")) Outcome {
        const slot_at = at +% 4;
        if (!taken.execute_slot) {
            self.delay = .{ .word = 0, .at = slot_at, .target = taken.target, .execute = false };
            self.pc = slot_at;
            return .retired;
        }
        switch (self.fetchWord(m, slot_at)) {
            .word => |word| {
                self.delay = .{ .word = word, .at = slot_at, .target = taken.target, .execute = true };
                self.pc = slot_at;
                return .retired;
            },
            .flow => |flow| switch (flow) {
                .stop => {
                    self.stopAt(slot_at);
                    return .retired;
                },
                .except => |info| {
                    const outcome = self.enter(slot_at, taken.target, true, info);
                    if (outcome == .consumed) return .retired;
                    return outcome;
                },
                else => {
                    self.stopAt(slot_at);
                    return .stopped;
                },
            },
        }
    }

    fn apply(self: *Cpu, flow: Flow, at: u64, next_pc: u64, in_slot: bool) Outcome {
        return switch (flow) {
            .stop => {
                self.stopAt(at);
                return .stopped;
            },
            .except => |info| self.enter(at, next_pc, in_slot, info),
            else => {
                self.stopAt(at);
                return .stopped;
            },
        };
    }

    fn enter(self: *Cpu, at: u64, next_pc: u64, in_slot: bool, info: ExcInfo) Outcome {
        if (info.nested) {
            self.cop0.cause = (self.cop0.cause & ~@as(u64, 0x7C)) | (@as(u64, @intFromEnum(info.code)) << 2);
            if (info.bad) |addr| self.cop0.bad_vaddr = addr;
            self.pc = info.vector orelse self.cop0.vector();
            self.link = null;
            self.delay = null;
            return .consumed;
        }
        const restart = if (in_slot) at -% 4 else if (info.skip) next_pc else at;
        if (self.cop0.raise(info.code, restart, in_slot, info.bad, info.ce, info.vector)) |dest| {
            self.pc = dest;
            self.link = null;
            self.delay = null;
            return .consumed;
        }
        self.stopAt(at);
        return .stopped;
    }

    fn stopAt(self: *Cpu, at: u64) void {
        self.pc = at;
        self.stopped = true;
        self.link = null;
        self.delay = null;
    }

    fn reg(self: *const Cpu, index: u5) u64 {
        if (index == 0) return 0;
        return self.r[index];
    }

    fn setReg(self: *Cpu, index: u5, value: u64) void {
        if (index == 0) return;
        self.r[index] = value;
    }

    fn issue(self: *Cpu, m: *Machine, word: u32, at: u64) Flow {
        const source = rs(word);
        const dest = rt(word);
        const immediate = imm(word);
        switch (word >> 26) {
            0 => return self.special(word, at),
            1 => return self.regimm(word, at),
            2 => return self.jump(at, jumpTarget(at, word), null),
            3 => return self.jump(at, jumpTarget(at, word), 31),
            4 => return self.branchIf(at, immediate, self.reg(source) == self.reg(dest), false, false),
            5 => return self.branchIf(at, immediate, self.reg(source) != self.reg(dest), false, false),
            6 => return self.branchIf(at, immediate, @as(i64, @bitCast(self.reg(source))) <= 0, false, false),
            7 => return self.branchIf(at, immediate, @as(i64, @bitCast(self.reg(source))) > 0, false, false),
            0x08 => return self.aluAdd(self.reg(source), sext16(immediate), dest, .w32, true, false),
            0x09 => return self.aluAdd(self.reg(source), sext16(immediate), dest, .w32, false, false),
            0x0A => return self.setLess(dest, signedLess(self.reg(source), sext16(immediate))),
            0x0B => return self.setLess(dest, self.reg(source) < sext16(immediate)),
            0x0C => return self.logicImm(source, dest, immediate, .@"and"),
            0x0D => return self.logicImm(source, dest, immediate, .@"or"),
            0x0E => return self.logicImm(source, dest, immediate, .xor),
            0x0F => {
                self.setReg(dest, sext32(@as(u32, immediate) << 16));
                return .next;
            },
            0x10 => return self.cop0Inst(word),
            0x11 => return self.cop1Inst(word, at),
            0x12 => return self.coprocessor(2),
            0x13 => return self.cop1OrReserved(word),
            0x14 => return self.branchIf(at, immediate, self.reg(source) == self.reg(dest), true, false),
            0x15 => return self.branchIf(at, immediate, self.reg(source) != self.reg(dest), true, false),
            0x16 => return self.branchIf(at, immediate, @as(i64, @bitCast(self.reg(source))) <= 0, true, false),
            0x17 => return self.branchIf(at, immediate, @as(i64, @bitCast(self.reg(source))) > 0, true, false),
            0x18 => return self.aluAdd(self.reg(source), sext16(immediate), dest, .w64, true, false),
            0x19 => return self.aluAdd(self.reg(source), sext16(immediate), dest, .w64, false, false),
            0x1A => return self.partial(m, self.ea(source, immediate), dest, true, true, false),
            0x1B => return self.partial(m, self.ea(source, immediate), dest, true, false, false),
            0x20 => return self.loadReg(m, self.ea(source, immediate), .byte, dest, .s8),
            0x21 => return self.loadReg(m, self.ea(source, immediate), .half, dest, .s16),
            0x22 => return self.partial(m, self.ea(source, immediate), dest, false, true, false),
            0x23 => return self.loadReg(m, self.ea(source, immediate), .word, dest, .s32),
            0x24 => return self.loadReg(m, self.ea(source, immediate), .byte, dest, .u8),
            0x25 => return self.loadReg(m, self.ea(source, immediate), .half, dest, .u16),
            0x26 => return self.partial(m, self.ea(source, immediate), dest, false, false, false),
            0x27 => return self.loadReg(m, self.ea(source, immediate), .word, dest, .u32),
            0x28 => return self.storeReg(m, self.ea(source, immediate), .byte, dest),
            0x29 => return self.storeReg(m, self.ea(source, immediate), .half, dest),
            0x2A => return self.partial(m, self.ea(source, immediate), dest, false, true, true),
            0x2B => return self.storeReg(m, self.ea(source, immediate), .word, dest),
            0x2C => return self.partial(m, self.ea(source, immediate), dest, true, true, true),
            0x2D => return self.partial(m, self.ea(source, immediate), dest, true, false, true),
            0x2E => return self.partial(m, self.ea(source, immediate), dest, false, false, true),
            0x2F => return .next,
            0x30 => return self.linked(m, self.ea(source, immediate), .word, dest, false),
            0x31 => return self.cop1Mem(m, word, false, false),
            0x35 => return self.cop1Mem(m, word, true, false),
            0x39 => return self.cop1Mem(m, word, false, true),
            0x3D => return self.cop1Mem(m, word, true, true),
            0x32, 0x36, 0x3A, 0x3E => return self.coprocessor(2),
            0x34 => return self.linked(m, self.ea(source, immediate), .double, dest, false),
            0x37 => return self.loadReg(m, self.ea(source, immediate), .double, dest, .u64),
            0x38 => return self.linked(m, self.ea(source, immediate), .word, dest, true),
            0x3C => return self.linked(m, self.ea(source, immediate), .double, dest, true),
            0x3F => return self.storeReg(m, self.ea(source, immediate), .double, dest),
            else => return .{ .except = .{ .code = .ri } },
        }
    }

    fn cop0Inst(self: *Cpu, word: u32) Flow {
        if ((word >> 25) & 1 == 1) {
            return switch (word) {
                0x42000001 => self.tlbr(),
                0x42000002 => self.tlbwi(),
                0x42000006 => self.tlbwr(),
                0x42000008 => self.tlbp(),
                0x42000018 => .{ .transfer = self.cop0.eret() },
                else => .{ .except = .{ .code = .ri } },
            };
        }
        if (word & 0x7FF != 0) return .{ .except = .{ .code = .ri } };
        const op = rs(word);
        const wide = op == 1 or op == 5;
        const writing = op == 4 or op == 5;
        if (op != 0 and op != 1 and !writing) return .{ .except = .{ .code = .ri } };
        if (writing) {
            return switch (self.cop0.write(rd(word), self.reg(rt(word)), wide)) {
                .ok => .next,
                .absent => .{ .except = .{ .code = .ri } },
                .stop => .stop,
            };
        }
        const value = self.cop0.read(rd(word), wide) orelse return .{ .except = .{ .code = .ri } };
        self.setReg(rt(word), value);
        return .next;
    }

    fn tlbr(self: *Cpu) Flow {
        const index = tlbIndex(self.cop0.index) orelse return .stop;
        self.tlb.read(&self.cop0, index);
        return .next;
    }

    fn tlbwi(self: *Cpu) Flow {
        const index = tlbIndex(self.cop0.index) orelse return .stop;
        if (!self.tlb.write(&self.cop0, index)) return .stop;
        return .next;
    }

    fn tlbwr(self: *Cpu) Flow {
        const index = tlbIndex(self.cop0.random) orelse return .stop;
        if (!self.tlb.write(&self.cop0, index)) return .stop;
        return .next;
    }

    fn tlbp(self: *Cpu) Flow {
        switch (self.tlb.probe(&self.cop0)) {
            .hit => |index| self.cop0.index = index,
            .miss => self.cop0.index = 1 << 31,
            .conflict => return .stop,
        }
        return .next;
    }

    fn coprocessor(self: *Cpu, which: u2) Flow {
        _ = self;
        return .{ .except = .{ .code = .cpu, .ce = which } };
    }

    fn cop1Enabled(self: *const Cpu) bool {
        return self.cop0.status & cop0_mod.Cop0.cu1 != 0;
    }

    fn cop1OrReserved(self: *Cpu, word: u32) Flow {
        _ = word;
        if (!self.cop1Enabled()) return .{ .except = .{ .code = .cpu, .ce = 1 } };
        return .{ .except = .{ .code = .ri } };
    }

    fn cop1Inst(self: *Cpu, word: u32, at: u64) Flow {
        if (!self.cop1Enabled()) return .{ .except = .{ .code = .cpu, .ce = 1 } };
        const fr = self.cop0.status & (1 << 26) != 0;
        return switch (self.cop1.exec(fr, word, self.reg(rt(word)))) {
            .next => .next,
            .ri => .{ .except = .{ .code = .ri } },
            .fpe => .{ .except = .{ .code = .fpe } },
            .gpr => |value| {
                self.setReg(rt(word), value);
                return .next;
            },
            .branch => |taken| self.branchIf(at, imm(word), taken.taken, taken.likely, false),
        };
    }

    fn cop1Mem(self: *Cpu, m: *Machine, word: u32, double: bool, store: bool) Flow {
        if (!self.cop1Enabled()) return .{ .except = .{ .code = .cpu, .ce = 1 } };
        const fr = self.cop0.status & (1 << 26) != 0;
        const ft: u5 = rt(word);
        const addr = self.ea(rs(word), imm(word));
        const width: bus.Width = if (double) .double else .word;
        if (store) {
            const value: u64 = if (double) self.cop1.bits64(fr, ft) else self.cop1.bits32(fr, ft);
            if (self.virtWrite(m, addr, width, value)) |flow| return flow;
            self.link = null;
            return .next;
        }
        const loaded = switch (self.virtRead(m, addr, width)) {
            .flow => |flow| return flow,
            .value => |value| value,
        };
        if (double) self.cop1.write64(fr, ft, loaded) else self.cop1.write32(fr, ft, @truncate(loaded));
        return .next;
    }

    fn special(self: *Cpu, word: u32, at: u64) Flow {
        const amount_reg = rs(word);
        const source = rt(word);
        const dest = rd(word);
        switch (word & 0x3F) {
            0x00 => return self.shift32(source, dest, sa(word), .sll),
            0x02 => return self.shift32(source, dest, sa(word), .srl),
            0x03 => return self.shift32(source, dest, sa(word), .sra),
            0x04 => return self.shift32(source, dest, @truncate(self.reg(amount_reg)), .sll),
            0x06 => return self.shift32(source, dest, @truncate(self.reg(amount_reg)), .srl),
            0x07 => return self.shift32(source, dest, @truncate(self.reg(amount_reg)), .sra),
            0x08 => return self.jump(at, self.reg(amount_reg), null),
            0x09 => {
                const target = self.reg(amount_reg);
                return self.jump(at, target, dest);
            },
            0x0C => return .{ .except = .{ .code = .sys, .skip = true } },
            0x0D => return .{ .except = .{ .code = .bp } },
            0x0F => return .next,
            0x10 => {
                self.setReg(dest, self.hi);
                return .next;
            },
            0x11 => {
                self.hi = self.reg(amount_reg);
                return .next;
            },
            0x12 => {
                self.setReg(dest, self.lo);
                return .next;
            },
            0x13 => {
                self.lo = self.reg(amount_reg);
                return .next;
            },
            0x14 => return self.shift64(source, dest, @truncate(self.reg(amount_reg)), .sll),
            0x16 => return self.shift64(source, dest, @truncate(self.reg(amount_reg)), .srl),
            0x17 => return self.shift64(source, dest, @truncate(self.reg(amount_reg)), .sra),
            0x18 => {
                self.multiply32(self.reg(amount_reg), self.reg(source), true);
                return .next;
            },
            0x19 => {
                self.multiply32(self.reg(amount_reg), self.reg(source), false);
                return .next;
            },
            0x1A => {
                const result = divide32(self.reg(amount_reg), self.reg(source), true);
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x1B => {
                const result = divide32(self.reg(amount_reg), self.reg(source), false);
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x1C => {
                const result = multiplySigned(self.reg(amount_reg), self.reg(source));
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x1D => {
                const result = multiply128(self.reg(amount_reg), self.reg(source));
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x1E => {
                const result = divide64(self.reg(amount_reg), self.reg(source), true);
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x1F => {
                const result = divide64(self.reg(amount_reg), self.reg(source), false);
                self.hi = result.hi;
                self.lo = result.lo;
                return .next;
            },
            0x20 => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w32, true, false),
            0x21 => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w32, false, false),
            0x22 => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w32, true, true),
            0x23 => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w32, false, true),
            0x24 => return self.logic(amount_reg, source, dest, .@"and"),
            0x25 => return self.logic(amount_reg, source, dest, .@"or"),
            0x26 => return self.logic(amount_reg, source, dest, .xor),
            0x27 => return self.logic(amount_reg, source, dest, .nor),
            0x2A => return self.setLess(dest, signedLess(self.reg(amount_reg), self.reg(source))),
            0x2B => return self.setLess(dest, self.reg(amount_reg) < self.reg(source)),
            0x2C => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w64, true, false),
            0x2D => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w64, false, false),
            0x2E => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w64, true, true),
            0x2F => return self.aluAdd(self.reg(amount_reg), self.reg(source), dest, .w64, false, true),
            0x30 => return trap(self.reg(amount_reg), self.reg(source), .ge),
            0x31 => return trap(self.reg(amount_reg), self.reg(source), .geu),
            0x32 => return trap(self.reg(amount_reg), self.reg(source), .lt),
            0x33 => return trap(self.reg(amount_reg), self.reg(source), .ltu),
            0x34 => return trap(self.reg(amount_reg), self.reg(source), .eq),
            0x36 => return trap(self.reg(amount_reg), self.reg(source), .ne),
            0x38 => return self.shift64(source, dest, sa(word), .sll),
            0x3A => return self.shift64(source, dest, sa(word), .srl),
            0x3B => return self.shift64(source, dest, sa(word), .sra),
            0x3C => return self.shift64(source, dest, @as(u6, sa(word)) + 32, .sll),
            0x3E => return self.shift64(source, dest, @as(u6, sa(word)) + 32, .srl),
            0x3F => return self.shift64(source, dest, @as(u6, sa(word)) + 32, .sra),
            else => return .{ .except = .{ .code = .ri } },
        }
    }

    fn regimm(self: *Cpu, word: u32, at: u64) Flow {
        const source = self.reg(rs(word));
        const immediate = imm(word);
        const negative = @as(i64, @bitCast(source)) < 0;
        const compared = sext16(immediate);
        switch (rt(word)) {
            0x00 => return self.branchIf(at, immediate, negative, false, false),
            0x01 => return self.branchIf(at, immediate, !negative, false, false),
            0x02 => return self.branchIf(at, immediate, negative, true, false),
            0x03 => return self.branchIf(at, immediate, !negative, true, false),
            0x08 => return trap(source, compared, .ge),
            0x09 => return trap(source, compared, .geu),
            0x0A => return trap(source, compared, .lt),
            0x0B => return trap(source, compared, .ltu),
            0x0C => return trap(source, compared, .eq),
            0x0E => return trap(source, compared, .ne),
            0x10 => return self.branchIf(at, immediate, negative, false, true),
            0x11 => return self.branchIf(at, immediate, !negative, false, true),
            0x12 => return self.branchIf(at, immediate, negative, true, true),
            0x13 => return self.branchIf(at, immediate, !negative, true, true),
            else => return .{ .except = .{ .code = .ri } },
        }
    }

    fn jump(self: *Cpu, at: u64, target: u64, link_rd: ?u5) Flow {
        if (link_rd) |dest| self.setReg(dest, at +% 8);
        return .{ .branch = .{ .target = target, .execute_slot = true } };
    }

    fn branchIf(self: *Cpu, at: u64, immediate: u16, taken: bool, likely: bool, link: bool) Flow {
        if (link) self.setReg(31, at +% 8);
        return .{ .branch = .{
            .target = if (taken) branchTarget(at, immediate) else at +% 8,
            .execute_slot = taken or !likely,
        } };
    }

    fn aluAdd(self: *Cpu, a: u64, b: u64, dest: u5, width: IntWidth, traps: bool, subtract: bool) Flow {
        if (width == .w32) {
            const av: i32 = @bitCast(@as(u32, @truncate(a)));
            const bv: i32 = @bitCast(@as(u32, @truncate(b)));
            if (subtract) {
                const result = @subWithOverflow(av, bv);
                if (traps and result[1] == 1) return .{ .except = .{ .code = .ov } };
                self.setReg(dest, sext32(@bitCast(result[0])));
            } else {
                const result = @addWithOverflow(av, bv);
                if (traps and result[1] == 1) return .{ .except = .{ .code = .ov } };
                self.setReg(dest, sext32(@bitCast(result[0])));
            }
            return .next;
        }
        const av: i64 = @bitCast(a);
        const bv: i64 = @bitCast(b);
        if (subtract) {
            const result = @subWithOverflow(av, bv);
            if (traps and result[1] == 1) return .{ .except = .{ .code = .ov } };
            self.setReg(dest, @bitCast(result[0]));
        } else {
            const result = @addWithOverflow(av, bv);
            if (traps and result[1] == 1) return .{ .except = .{ .code = .ov } };
            self.setReg(dest, @bitCast(result[0]));
        }
        return .next;
    }

    fn shift32(self: *Cpu, source: u5, dest: u5, amount: u5, kind: ShiftKind) Flow {
        const w: u32 = @truncate(self.reg(source));
        const out: u32 = switch (kind) {
            .sll => w << amount,
            .srl => w >> amount,
            .sra => @bitCast(@as(i32, @bitCast(w)) >> amount),
        };
        self.setReg(dest, sext32(out));
        return .next;
    }

    fn shift64(self: *Cpu, source: u5, dest: u5, amount: u6, kind: ShiftKind) Flow {
        const w = self.reg(source);
        const out: u64 = switch (kind) {
            .sll => w << amount,
            .srl => w >> amount,
            .sra => @bitCast(@as(i64, @bitCast(w)) >> amount),
        };
        self.setReg(dest, out);
        return .next;
    }

    fn multiply32(self: *Cpu, a: u64, b: u64, signed: bool) void {
        const prod: u64 = if (signed) blk: {
            const av: i32 = @bitCast(@as(u32, @truncate(a)));
            const bv: i32 = @bitCast(@as(u32, @truncate(b)));
            break :blk @bitCast(@as(i64, av) * @as(i64, bv));
        } else @as(u64, @as(u32, @truncate(a))) * @as(u64, @as(u32, @truncate(b)));
        self.lo = sext32(@truncate(prod));
        self.hi = sext32(@truncate(prod >> 32));
    }

    const Logic = enum { @"and", @"or", xor, nor };

    fn logic(self: *Cpu, a: u5, b: u5, dest: u5, op: Logic) Flow {
        const av = self.reg(a);
        const bv = self.reg(b);
        const result: u64 = switch (op) {
            .@"and" => av & bv,
            .@"or" => av | bv,
            .xor => av ^ bv,
            .nor => ~(av | bv),
        };
        self.setReg(dest, result);
        return .next;
    }

    fn logicImm(self: *Cpu, source: u5, dest: u5, immediate: u16, op: Logic) Flow {
        const av = self.reg(source);
        const bv: u64 = immediate;
        const result: u64 = switch (op) {
            .@"and" => av & bv,
            .@"or" => av | bv,
            .xor => av ^ bv,
            .nor => ~(av | bv),
        };
        self.setReg(dest, result);
        return .next;
    }

    fn setLess(self: *Cpu, dest: u5, less: bool) Flow {
        self.setReg(dest, @intFromBool(less));
        return .next;
    }

    fn ea(self: *const Cpu, source: u5, immediate: u16) u64 {
        return self.reg(source) +% sext16(immediate);
    }

    fn loadReg(self: *Cpu, m: *Machine, addr: u64, width: bus.Width, dest: u5, extend: Extend) Flow {
        const value = switch (self.virtRead(m, addr, width)) {
            .flow => |flow| return flow,
            .value => |loaded| loaded,
        };
        const extended: u64 = switch (extend) {
            .s8 => sext8(@truncate(value)),
            .u8 => value & 0xFF,
            .s16 => sext16(@truncate(value)),
            .u16 => value & 0xFFFF,
            .s32 => sext32(@truncate(value)),
            .u32 => value & 0xFFFFFFFF,
            .u64 => value,
        };
        self.setReg(dest, extended);
        return .next;
    }

    fn storeReg(self: *Cpu, m: *Machine, addr: u64, width: bus.Width, source: u5) Flow {
        if (self.virtWrite(m, addr, width, self.reg(source))) |flow| return flow;
        self.link = null;
        return .next;
    }

    fn linked(self: *Cpu, m: *Machine, addr: u64, width: bus.Width, dest: u5, store: bool) Flow {
        const physical = switch (self.resolve(addr, width, store)) {
            .flow => |flow| return flow,
            .physical => |value| value,
        };
        if (store) {
            const matches_link = if (self.link) |held| held == physical else false;
            if (!matches_link) {
                self.setReg(dest, 0);
                self.link = null;
                return .next;
            }
            const data = self.reg(dest);
            if (self.physWrite(m, physical, width, data)) |flow| return flow;
            self.setReg(dest, 1);
            self.link = null;
            return .next;
        }
        const value = switch (self.physRead(m, physical, width)) {
            .flow => |flow| return flow,
            .value => |loaded| loaded,
        };
        self.setReg(dest, if (width == .double) value else sext32(@truncate(value)));
        self.link = physical;
        self.cop0.lladdr = physical;
        return .next;
    }

    fn partial(self: *Cpu, m: *Machine, addr: u64, index: u5, double: bool, left: bool, store: bool) Flow {
        if (double) {
            const aligned = addr & ~@as(u64, 7);
            const low: u3 = @truncate(addr);
            const old = switch (self.virtRead(m, aligned, .double)) {
                .flow => |flow| return flow,
                .value => |loaded| loaded,
            };
            if (store) {
                const merged = if (left) mergeSdl(old, self.reg(index), low) else mergeSdr(old, self.reg(index), low);
                if (self.virtWrite(m, aligned, .double, merged)) |flow| return flow;
                self.link = null;
                return .next;
            }
            const merged = if (left) mergeLdl(self.reg(index), old, low) else mergeLdr(self.reg(index), old, low);
            self.setReg(index, merged);
            return .next;
        }
        const aligned = addr & ~@as(u64, 3);
        const low: u2 = @truncate(addr);
        const old: u32 = switch (self.virtRead(m, aligned, .word)) {
            .flow => |flow| return flow,
            .value => |loaded| @truncate(loaded),
        };
        if (store) {
            const data: u32 = @truncate(self.reg(index));
            const merged: u32 = if (left) mergeSwl(old, data, low) else mergeSwr(old, data, low);
            if (self.virtWrite(m, aligned, .word, merged)) |flow| return flow;
            self.link = null;
            return .next;
        }
        const merged = if (left) mergeLwl(self.reg(index), old, low) else mergeLwr(self.reg(index), old, low);
        self.setReg(index, merged);
        return .next;
    }

    const Resolved = union(enum) { physical: u32, flow: Flow };
    const Loaded = union(enum) { value: u64, flow: Flow };

    fn resolve(self: *Cpu, addr: u64, width: bus.Width, store: bool) Resolved {
        if (!bus.aligned(addr, width)) {
            return .{ .flow = .{ .except = .{ .code = if (store) .ades else .adel, .bad = addr } } };
        }
        return switch (self.tlb.lookup(&self.cop0, addr, store)) {
            .physical => |phys| .{ .physical = phys },
            .address_error => .{ .flow = .{ .except = .{ .code = if (store) .ades else .adel, .bad = addr } } },
            .miss => .{ .flow = self.tlbFlow(addr, if (store) .tlbs else .tlbl, true) },
            .invalid => .{ .flow = self.tlbFlow(addr, if (store) .tlbs else .tlbl, false) },
            .modification => .{ .flow = self.tlbFlow(addr, .mod, false) },
            .conflict => .{ .flow = .stop },
        };
    }

    fn tlbFlow(self: *Cpu, addr: u64, code: cop0_mod.Code, miss: bool) Flow {
        self.cop0.noteTlb(addr);
        const exl = self.cop0.status & 2 != 0;
        const erl = self.cop0.status & 4 != 0;
        const vector = if (!miss or exl or erl) self.cop0.vector() else self.cop0.refillVector(addr > 0xFFFFFFFF);
        return .{ .except = .{
            .code = code,
            .bad = addr,
            .vector = vector,
            .nested = exl and !erl,
        } };
    }

    fn virtRead(self: *Cpu, m: *Machine, addr: u64, width: bus.Width) Loaded {
        switch (self.resolve(addr, width, false)) {
            .flow => |flow| return .{ .flow = flow },
            .physical => |phys| return self.physRead(m, phys, width),
        }
    }

    fn virtWrite(self: *Cpu, m: *Machine, addr: u64, width: bus.Width, value: u64) ?Flow {
        switch (self.resolve(addr, width, true)) {
            .flow => |flow| return flow,
            .physical => |phys| return self.physWrite(m, phys, width, value),
        }
    }

    fn physRead(self: *Cpu, m: *Machine, phys: u32, width: bus.Width) Loaded {
        _ = self;
        const nbytes = width.bytes();
        if (@as(u64, phys) + nbytes <= m.size) {
            return .{ .value = readRam(m.rdram[phys..][0..nbytes]) };
        }
        return switch (m.read(.physical, phys, width)) {
            .value => |value| .{ .value = value },
            .fault => |fault| .{ .flow = memoryFault(fault, false) },
        };
    }

    fn physWrite(self: *Cpu, m: *Machine, phys: u32, width: bus.Width, value: u64) ?Flow {
        _ = self;
        const nbytes = width.bytes();
        if (@as(u64, phys) + nbytes <= m.size) {
            writeRam(m.rdram[phys..][0..nbytes], value);
            return null;
        }
        if (m.write(.physical, phys, width, value)) |fault| return memoryFault(fault, true);
        return null;
    }

    fn fetchWord(self: *Cpu, m: *Machine, pc: u64) union(enum) { word: u32, flow: Flow } {
        return switch (self.virtRead(m, pc, .word)) {
            .value => |value| .{ .word = @intCast(value) },
            .flow => |flow| .{ .flow = flow },
        };
    }

    /// The bytes of an aligned address whose translation lands in RDRAM.
    /// Null for a device, a miss, a fault, or a misaligned address. The caller then uses `step`.
    inline fn ramBytes(self: *Cpu, m: *Machine, addr: u64, comptime len: u32, store: bool) ?*[len]u8 {
        if (addr & (len - 1) != 0) return null;
        const phys = switch (self.tlb.lookup(&self.cop0, addr, store)) {
            .physical => |value| value,
            else => return null,
        };
        if (@as(u64, phys) + len > m.rdram.len) return null;
        return m.rdram[phys..][0..len];
    }

    inline fn ramWord(self: *Cpu, m: *Machine, addr: u64) ?u32 {
        return std.mem.readInt(u32, self.ramBytes(m, addr, 4, false) orelse return null, .big);
    }

    /// `slt f, s, l` / `bnel f, r0, -2` / `addiu s, s, 1` counts s up to l and touches nothing else. An idle thread that measures load sits in it for half a frame.
    /// At the taken branch, step over the turns that leave the branch still taken. Returns the instructions those turns retire.
    fn countUp(self: *Cpu, m: *Machine, r: *[32]u64, pc: u64, word: u32, room: u32) u32 {
        if (imm(word) != 0xFFFE or rt(word) != 0) return 0;
        const flag = rs(word);
        const test_word = self.ramWord(m, pc -% 4) orelse return 0;
        if (test_word >> 26 != 0 or test_word & 0x3F != 0x2A or rd(test_word) != flag) return 0;
        const counter = rs(test_word);
        const bound = rt(test_word);
        if (counter == 0 or counter == flag or counter == bound or bound == flag) return 0;
        const add_word = self.ramWord(m, pc +% 4) orelse return 0;
        if (add_word != (0x09 << 26) | (@as(u32, counter) << 21) | (@as(u32, counter) << 16) | 1) return 0;
        const from: i64 = @bitCast(r[counter]);
        if (from != @as(i32, @truncate(from))) return 0;
        const to: i64 = @min(@as(i64, @bitCast(r[bound])), std.math.maxInt(i32));
        if (to - 1 <= from) return 0;
        const turns: u32 = @intCast(@min(to - 1 - from, room / 3));
        if (turns == 0) return 0;
        r[counter] = @bitCast(from + turns);
        r[flag] = 1;
        return turns * 3;
    }
};

/// A branch or jump that a quiet run has decided. Link 0 writes nothing.
const Jump = struct {
    target: u64,
    execute_slot: bool = true,
    link: u5 = 0,

    fn when(pc: u64, word: u32, taken: bool, likely: bool) Jump {
        return .{
            .target = if (taken) branchTarget(pc, imm(word)) else pc +% 8,
            .execute_slot = taken or !likely,
        };
    }
};

fn readRam(bytes: []const u8) u64 {
    return switch (bytes.len) {
        1 => bytes[0],
        2 => std.mem.readInt(u16, bytes[0..2], .big),
        4 => std.mem.readInt(u32, bytes[0..4], .big),
        8 => std.mem.readInt(u64, bytes[0..8], .big),
        else => unreachable,
    };
}

fn writeRam(bytes: []u8, value: u64) void {
    switch (bytes.len) {
        1 => bytes[0] = @truncate(value),
        2 => std.mem.writeInt(u16, bytes[0..2], @truncate(value), .big),
        4 => std.mem.writeInt(u32, bytes[0..4], @truncate(value), .big),
        8 => std.mem.writeInt(u64, bytes[0..8], value, .big),
        else => unreachable,
    }
}

fn tlbIndex(value: u64) ?u5 {
    if ((value & 0x7FFFFFFF) > 31) return null;
    return @truncate(value);
}

fn memoryFault(fault: bus.Fault, store: bool) Flow {
    if (fault.kind == .misaligned) {
        return .{ .except = .{ .code = if (store) .ades else .adel, .bad = fault.address } };
    }
    return .stop;
}

fn isBranchOrJump(word: u32) bool {
    switch (word >> 26) {
        0 => {
            const funct = word & 0x3F;
            return funct == 0x08 or funct == 0x09;
        },
        1 => return switch ((word >> 16) & 31) {
            0, 1, 2, 3, 0x10, 0x11, 0x12, 0x13 => true,
            else => false,
        },
        2, 3, 4, 5, 6, 7, 0x14, 0x15, 0x16, 0x17 => return true,
        0x11 => return (word >> 21) & 31 == 8,
        else => return false,
    }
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
fn sa(word: u32) u5 {
    return @truncate(word >> 6);
}
fn imm(word: u32) u16 {
    return @truncate(word);
}

fn sext8(value: u8) u64 {
    return @bitCast(@as(i64, @as(i8, @bitCast(value))));
}
fn sext16(value: u16) u64 {
    return @bitCast(@as(i64, @as(i16, @bitCast(value))));
}
fn sext32(value: u32) u64 {
    return @bitCast(@as(i64, @as(i32, @bitCast(value))));
}

fn signedLess(a: u64, b: u64) bool {
    return @as(i64, @bitCast(a)) < @as(i64, @bitCast(b));
}

fn branchTarget(pc: u64, immediate: u16) u64 {
    return pc +% 4 +% (sext16(immediate) << 2);
}

fn jumpTarget(pc: u64, word: u32) u64 {
    const region = (pc +% 4) & ~@as(u64, 0x0FFFFFFF);
    return region | (@as(u64, word & 0x03FFFFFF) << 2);
}

fn trap(a: u64, b: u64, cond: Cond) Flow {
    const fires = switch (cond) {
        .ge => @as(i64, @bitCast(a)) >= @as(i64, @bitCast(b)),
        .geu => a >= b,
        .lt => @as(i64, @bitCast(a)) < @as(i64, @bitCast(b)),
        .ltu => a < b,
        .eq => a == b,
        .ne => a != b,
    };
    if (fires) return .{ .except = .{ .code = .tr } };
    return .next;
}

/// 64×64 → 128 schoolbook product. Overflowing multiply does not return the high half.
fn multiply128(a: u64, b: u64) Product {
    const a0 = a & 0xFFFFFFFF;
    const a1 = a >> 32;
    const b0 = b & 0xFFFFFFFF;
    const b1 = b >> 32;
    const p0 = a0 * b0;
    const p1 = a1 * b0;
    const p2 = a0 * b1;
    const p3 = a1 * b1;
    const mid = (p0 >> 32) + (p1 & 0xFFFFFFFF) + (p2 & 0xFFFFFFFF);
    return .{
        .lo = (p0 & 0xFFFFFFFF) | ((mid & 0xFFFFFFFF) << 32),
        .hi = p3 + (p1 >> 32) + (p2 >> 32) + (mid >> 32),
    };
}

fn multiplySigned(a: u64, b: u64) Product {
    const a_neg = @as(i64, @bitCast(a)) < 0;
    const b_neg = @as(i64, @bitCast(b)) < 0;
    const mag = multiply128(if (a_neg) 0 -% a else a, if (b_neg) 0 -% b else b);
    if (a_neg != b_neg) return negate128(mag.hi, mag.lo);
    return mag;
}

fn negate128(hi: u64, lo: u64) Product {
    const nlo = 0 -% lo;
    const borrow: u64 = @intFromBool(lo != 0);
    return .{ .hi = 0 -% hi -% borrow, .lo = nlo };
}

fn divide32(dividend: u64, divisor: u64, signed: bool) Product {
    const n: u32 = @truncate(dividend);
    const d: u32 = @truncate(divisor);
    if (d == 0) {
        const negative = signed and @as(i32, @bitCast(n)) < 0;
        return .{ .lo = sext32(if (negative) 1 else 0xFFFFFFFF), .hi = sext32(n) };
    }
    if (signed and n == 0x80000000 and d == 0xFFFFFFFF) return .{ .lo = sext32(n), .hi = sext32(0) };
    if (signed) {
        const ns: i32 = @bitCast(n);
        const ds: i32 = @bitCast(d);
        return .{
            .lo = sext32(@bitCast(@divTrunc(ns, ds))),
            .hi = sext32(@bitCast(@rem(ns, ds))),
        };
    }
    return .{ .lo = sext32(n / d), .hi = sext32(n % d) };
}

fn divide64(n: u64, d: u64, signed: bool) Product {
    if (d == 0) {
        const negative = signed and @as(i64, @bitCast(n)) < 0;
        return .{ .lo = if (negative) 1 else 0xFFFFFFFFFFFFFFFF, .hi = n };
    }
    if (signed and n == 0x8000000000000000 and d == 0xFFFFFFFFFFFFFFFF) return .{ .lo = n, .hi = 0 };
    if (signed) {
        const ns: i64 = @bitCast(n);
        const ds: i64 = @bitCast(d);
        return .{ .lo = @bitCast(@divTrunc(ns, ds)), .hi = @bitCast(@rem(ns, ds)) };
    }
    return .{ .lo = n / d, .hi = n % d };
}

fn mergeLwl(old: u64, word: u32, low: u2) u64 {
    const shift: u5 = @as(u5, low) << 3;
    const mask = @as(u32, 0xFFFFFFFF) << shift;
    const merged = (@as(u32, @truncate(old)) & ~mask) | ((word << shift) & mask);
    return sext32(merged);
}

fn mergeLwr(old: u64, word: u32, low: u2) u64 {
    const shift: u5 = (@as(u5, 3) - @as(u5, low)) << 3;
    const mask = @as(u32, 0xFFFFFFFF) >> shift;
    const merged = (@as(u32, @truncate(old)) & ~mask) | ((word >> shift) & mask);
    return sext32(merged);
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

fn mergeLdl(old: u64, word: u64, low: u3) u64 {
    const shift: u6 = @as(u6, low) << 3;
    const mask = (~@as(u64, 0)) << shift;
    return (old & ~mask) | ((word << shift) & mask);
}

fn mergeLdr(old: u64, word: u64, low: u3) u64 {
    const shift: u6 = (@as(u6, 7) - @as(u6, low)) << 3;
    const mask = (~@as(u64, 0)) >> shift;
    return (old & ~mask) | ((word >> shift) & mask);
}

fn mergeSdl(old: u64, data: u64, low: u3) u64 {
    const shift: u6 = @as(u6, low) << 3;
    const mask = (~@as(u64, 0)) >> shift;
    return (old & ~mask) | ((data >> shift) & mask);
}

fn mergeSdr(old: u64, data: u64, low: u3) u64 {
    const shift: u6 = (@as(u6, 7) - @as(u6, low)) << 3;
    const mask = (~@as(u64, 0)) << shift;
    return (old & ~mask) | ((data << shift) & mask);
}

fn fresh() !Machine {
    return Machine.init(std.testing.allocator, &.{}, machine_mod.rdram_4mib);
}

fn runWord(m: *Machine, word: u32) void {
    std.mem.writeInt(u32, m.rdram[0x1000..][0..4], word, .big);
    m.cpu.pc = 0x80001000;
    m.cpu.delay = null;
    m.cpu.stopped = false;
    m.cpu.run(m, 1);
}

fn runProgram(m: *Machine, program: []const u32, retired: u32) void {
    for (program, 0..) |word, index| {
        const at = 0x1000 + index * 4;
        std.mem.writeInt(u32, m.rdram[at..][0..4], word, .big);
    }
    m.cpu.pc = 0x80001000;
    m.cpu.delay = null;
    m.cpu.stopped = false;
    m.cpu.run(m, retired);
}

fn encR(rs_: u32, rt_: u32, rd_: u32, sa_: u32, funct: u32) u32 {
    return (rs_ << 21) | (rt_ << 16) | (rd_ << 11) | (sa_ << 6) | funct;
}
fn encI(op: u32, rs_: u32, rt_: u32, immediate: u32) u32 {
    return (op << 26) | (rs_ << 21) | (rt_ << 16) | (immediate & 0xFFFF);
}
fn encJ(op: u32, index: u32) u32 {
    return (op << 26) | (index & 0x03FFFFFF);
}
fn encCop(rs_: u32, rt_: u32, rd_: u32) u32 {
    return (0x10 << 26) | (rs_ << 21) | (rt_ << 16) | (rd_ << 11);
}

fn expectReg(m: *const Machine, index: usize, value: u64) !void {
    try std.testing.expectEqual(value, m.cpu.r[index]);
}

fn expectGeneral(m: *const Machine, code: u5, epc: u64) !void {
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(cop0_mod.Cop0.general_vector, m.cpu.pc);
    try std.testing.expectEqual(code, m.cpu.cop0.excCode());
    try std.testing.expectEqual(epc, m.cpu.cop0.epc);
    try std.testing.expect(m.cpu.cop0.status & 2 != 0);
}

test "a zero budget does not fetch" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.pc = 0;
    m.cpu.run(&m, 0);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.pc);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u32, 0), m.cpu.count);
}

test "register 0 reads as zero and ignores writes" {
    var m = try fresh();
    defer m.deinit();
    runProgram(&m, &.{
        encI(9, 0, 0, 5), // addiu r0, r0, 5
        encI(9, 0, 1, 1), // addiu r1, r0, 1
    }, 2);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 0, 0);
    try expectReg(&m, 1, 1);
}

test "arithmetic, shifts, multiply, and divide" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 5;
    m.cpu.r[2] = 3;

    runWord(&m, encR(1, 2, 3, 0, 0x20)); // add
    try expectReg(&m, 3, 8);
    runWord(&m, encR(1, 2, 3, 0, 0x21)); // addu
    try expectReg(&m, 3, 8);
    runWord(&m, encR(1, 2, 3, 0, 0x22)); // sub
    try expectReg(&m, 3, 2);
    runWord(&m, encR(1, 2, 3, 0, 0x23)); // subu
    try expectReg(&m, 3, 2);
    runWord(&m, encR(1, 2, 3, 0, 0x24)); // and
    try expectReg(&m, 3, 1);
    runWord(&m, encR(1, 2, 3, 0, 0x25)); // or
    try expectReg(&m, 3, 7);
    runWord(&m, encR(1, 2, 3, 0, 0x26)); // xor
    try expectReg(&m, 3, 6);
    runWord(&m, encR(1, 2, 3, 0, 0x27)); // nor
    try expectReg(&m, 3, ~@as(u64, 7));
    runWord(&m, encR(1, 2, 3, 0, 0x2A)); // slt
    try expectReg(&m, 3, 0);
    runWord(&m, encR(2, 1, 3, 0, 0x2A)); // slt
    try expectReg(&m, 3, 1);
    runWord(&m, encR(1, 2, 3, 0, 0x2B)); // sltu
    try expectReg(&m, 3, 0);
    runWord(&m, encR(1, 2, 3, 0, 0x2C)); // dadd
    try expectReg(&m, 3, 8);
    runWord(&m, encR(1, 2, 3, 0, 0x2D)); // daddu
    try expectReg(&m, 3, 8);
    runWord(&m, encR(1, 2, 3, 0, 0x2E)); // dsub
    try expectReg(&m, 3, 2);
    runWord(&m, encR(1, 2, 3, 0, 0x2F)); // dsubu
    try expectReg(&m, 3, 2);

    runWord(&m, encI(8, 1, 3, 3)); // addi
    try expectReg(&m, 3, 8);
    runWord(&m, encI(9, 1, 3, 0xFFFF)); // addiu -1
    try expectReg(&m, 3, 4);
    runWord(&m, encI(0x18, 1, 3, 3)); // daddi
    try expectReg(&m, 3, 8);
    runWord(&m, encI(0x19, 1, 3, 0xFFFF)); // daddiu -1
    try expectReg(&m, 3, 4);
    runWord(&m, encI(0x0A, 2, 3, 5)); // slti
    try expectReg(&m, 3, 1);
    m.cpu.r[1] = 0;
    runWord(&m, encI(0x0B, 1, 3, 0xFFFF)); // sltiu r3, r1, -1  (unsigned < all ones)
    try expectReg(&m, 3, 1);
    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    runWord(&m, encI(0x0C, 1, 3, 0x0FF0)); // andi zero-extends
    try expectReg(&m, 3, 0x0FF0);
    runWord(&m, encI(0x0D, 0, 3, 0x8000)); // ori does not sign-extend
    try expectReg(&m, 3, 0x8000);
    runWord(&m, encI(0x0E, 1, 3, 0x00FF)); // xori
    try expectReg(&m, 3, 0xFFFFFFFFFFFFFF00);
    runWord(&m, encI(0x0F, 0, 3, 0xA1B2)); // lui
    try expectReg(&m, 3, 0xFFFFFFFFA1B20000);

    m.cpu.r[1] = 0x00000000FFFFFFFF;
    runWord(&m, encR(0, 1, 3, 0, 0x00)); // sll 0 sign-extends
    try expectReg(&m, 3, 0xFFFFFFFFFFFFFFFF);
    runWord(&m, encR(0, 1, 3, 4, 0x02)); // srl 4
    try expectReg(&m, 3, 0x0FFFFFFF);
    m.cpu.r[1] = 0x0000000080000000;
    runWord(&m, encR(0, 1, 3, 4, 0x03)); // sra 4
    try expectReg(&m, 3, 0xFFFFFFFFF8000000);
    m.cpu.r[1] = 4;
    m.cpu.r[2] = 1;
    runWord(&m, encR(1, 2, 3, 0, 0x04)); // sllv
    try expectReg(&m, 3, 0x10);
    m.cpu.r[2] = 0x80;
    runWord(&m, encR(1, 2, 3, 0, 0x06)); // srlv by 4
    try expectReg(&m, 3, 0x8);
    m.cpu.r[2] = 0x80000000;
    runWord(&m, encR(1, 2, 3, 0, 0x07)); // srav by 4
    try expectReg(&m, 3, 0xFFFFFFFFF8000000);

    m.cpu.r[1] = 0x100000000;
    runWord(&m, encR(0, 1, 3, 0, 0x38)); // dsll 0 keeps bit 32
    try expectReg(&m, 3, 0x100000000);
    runWord(&m, encR(0, 1, 3, 4, 0x3A)); // dsrl
    try expectReg(&m, 3, 0x10000000);
    m.cpu.r[1] = 0x8000000000000000;
    runWord(&m, encR(0, 1, 3, 1, 0x3B)); // dsra
    try expectReg(&m, 3, 0xC000000000000000);
    runWord(&m, encR(0, 1, 3, 0, 0x3C)); // dsll32
    try expectReg(&m, 3, 0);
    m.cpu.r[1] = 1;
    runWord(&m, encR(0, 1, 3, 0, 0x3C)); // dsll32
    try expectReg(&m, 3, 0x100000000);
    m.cpu.r[1] = 0x100000000;
    runWord(&m, encR(0, 1, 3, 0, 0x3E)); // dsrl32
    try expectReg(&m, 3, 1);
    m.cpu.r[1] = 0x8000000000000000;
    runWord(&m, encR(0, 1, 3, 0, 0x3F)); // dsra32
    try expectReg(&m, 3, 0xFFFFFFFF80000000);
    m.cpu.r[1] = 32;
    m.cpu.r[2] = 1;
    runWord(&m, encR(1, 2, 3, 0, 0x14)); // dsllv
    try expectReg(&m, 3, 0x100000000);
    m.cpu.r[2] = 0x100000000;
    runWord(&m, encR(1, 2, 3, 0, 0x16)); // dsrlv
    try expectReg(&m, 3, 1);
    m.cpu.r[2] = 0x8000000000000000;
    runWord(&m, encR(1, 2, 3, 0, 0x17)); // dsrav
    try expectReg(&m, 3, 0xFFFFFFFF80000000);

    m.cpu.r[1] = 5;
    m.cpu.r[2] = 7;
    runWord(&m, encR(1, 2, 0, 0, 0x18)); // mult
    try std.testing.expectEqual(@as(u64, 0), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 35), m.cpu.lo);
    runWord(&m, encR(0, 0, 3, 0, 0x12)); // mflo
    try expectReg(&m, 3, 35);
    runWord(&m, encR(0, 0, 3, 0, 0x10)); // mfhi
    try expectReg(&m, 3, 0);
    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    m.cpu.r[2] = 2;
    runWord(&m, encR(1, 2, 0, 0, 0x18)); // mult -1 * 2
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), m.cpu.lo);
    m.cpu.r[1] = 0xFFFFFFFF;
    runWord(&m, encR(1, 2, 0, 0, 0x19)); // multu
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), m.cpu.lo);

    m.cpu.r[1] = 7;
    m.cpu.r[2] = 2;
    runWord(&m, encR(1, 2, 0, 0, 0x1A)); // div
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 3), m.cpu.lo);
    m.cpu.r[1] = 0xFFFFFFFFFFFFFFF9; // -7
    runWord(&m, encR(1, 2, 0, 0, 0x1A));
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFD), m.cpu.lo);
    m.cpu.r[1] = 7;
    runWord(&m, encR(1, 2, 0, 0, 0x1B)); // divu
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 3), m.cpu.lo);

    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    m.cpu.r[2] = 2;
    runWord(&m, encR(1, 2, 0, 0, 0x1C)); // dmult
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), m.cpu.lo);
    runWord(&m, encR(1, 2, 0, 0, 0x1D)); // dmultu
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), m.cpu.lo);
    m.cpu.r[1] = 7;
    runWord(&m, encR(1, 2, 0, 0, 0x1E)); // ddiv
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 3), m.cpu.lo);
    runWord(&m, encR(1, 2, 0, 0, 0x1F)); // ddivu
    try std.testing.expectEqual(@as(u64, 1), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 3), m.cpu.lo);

    m.cpu.r[1] = 0xAABB;
    runWord(&m, encR(1, 0, 0, 0, 0x11)); // mthi
    try std.testing.expectEqual(@as(u64, 0xAABB), m.cpu.hi);
    runWord(&m, encR(1, 0, 0, 0, 0x13)); // mtlo
    try std.testing.expectEqual(@as(u64, 0xAABB), m.cpu.lo);

    const before = m.rdram[0];
    m.cpu.r[1] = 1;
    runWord(&m, encR(0, 0, 0, 0, 0x0F)); // sync
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 1, 1);
    runWord(&m, encI(0x2F, 0, 0, 0)); // cache
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 1, 1);
    try std.testing.expectEqual(before, m.rdram[0]);
}

test "division by zero and signed overflow" {
    var m = try fresh();
    defer m.deinit();

    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    m.cpu.r[2] = 0;
    runWord(&m, encR(1, 2, 0, 0, 0x1A)); // div negative
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 1), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.hi);
    m.cpu.r[1] = 5;
    runWord(&m, encR(1, 2, 0, 0, 0x1A)); // div non-negative
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 5), m.cpu.hi);
    runWord(&m, encR(1, 2, 0, 0, 0x1B)); // divu
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 5), m.cpu.hi);
    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    runWord(&m, encR(1, 2, 0, 0, 0x1E)); // ddiv negative
    try std.testing.expectEqual(@as(u64, 1), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.hi);
    m.cpu.r[1] = 5;
    runWord(&m, encR(1, 2, 0, 0, 0x1E)); // ddiv non-negative
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 5), m.cpu.hi);
    runWord(&m, encR(1, 2, 0, 0, 0x1F)); // ddivu
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 5), m.cpu.hi);

    m.cpu.r[1] = 0xFFFFFFFF80000000;
    m.cpu.r[2] = 0xFFFFFFFFFFFFFFFF;
    runWord(&m, encR(1, 2, 0, 0, 0x1A)); // most negative 32-bit / -1
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFF80000000), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.hi);
    m.cpu.r[1] = 0x8000000000000000;
    runWord(&m, encR(1, 2, 0, 0, 0x1E));
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x8000000000000000), m.cpu.lo);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.hi);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x7FFFFFFF;
    m.cpu.r[2] = 1;
    m.cpu.r[3] = 0x55;
    runWord(&m, encR(1, 2, 3, 0, 0x20)); // add overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x7FFFFFFF;
    m.cpu.r[3] = 0x55;
    runWord(&m, encI(8, 1, 3, 1)); // addi overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);
    runWord(&m, encI(9, 1, 3, 1)); // addiu wraps
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 3, 0xFFFFFFFF80000000);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0xFFFFFFFF80000000;
    m.cpu.r[2] = 1;
    m.cpu.r[3] = 0x55;
    runWord(&m, encR(1, 2, 3, 0, 0x22)); // sub overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);
    runWord(&m, encR(1, 2, 3, 0, 0x23)); // subu wraps
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 3, 0x7FFFFFFF);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x7FFFFFFFFFFFFFFF;
    m.cpu.r[2] = 1;
    m.cpu.r[3] = 0x55;
    runWord(&m, encR(1, 2, 3, 0, 0x2C)); // dadd overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);
    runWord(&m, encR(1, 2, 3, 0, 0x2D)); // daddu wraps
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 3, 0x8000000000000000);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x7FFFFFFFFFFFFFFF;
    m.cpu.r[3] = 0x55;
    runWord(&m, encI(0x18, 1, 3, 1)); // daddi overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x8000000000000000;
    m.cpu.r[2] = 1;
    m.cpu.r[3] = 0x55;
    runWord(&m, encR(1, 2, 3, 0, 0x2E)); // dsub overflow
    try expectGeneral(&m, 12, 0x80001000);
    try expectReg(&m, 3, 0x55);
}

test "a load is visible to the next instruction" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u64, m.rdram[0x2000..][0..8], 0x0102030405060708, .big);
    m.cpu.r[1] = 0x80002000;
    runProgram(&m, &.{
        encI(0x37, 1, 2, 0), // ld r2, 0(r1)
        encI(0x19, 2, 3, 1), // daddiu r3, r2, 1
    }, 2);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x0102030405060708);
    try expectReg(&m, 3, 0x0102030405060709);
}

test "loads, stores, and partial big-endian merges" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u64, m.rdram[0x2000..][0..8], 0xFFFEFDFCFBFAF9F8, .big);
    m.cpu.r[1] = 0x80002000;
    runWord(&m, encI(0x20, 1, 2, 0)); // lb
    try expectReg(&m, 2, 0xFFFFFFFFFFFFFFFF);
    runWord(&m, encI(0x24, 1, 2, 0)); // lbu
    try expectReg(&m, 2, 0xFF);
    runWord(&m, encI(0x21, 1, 2, 0)); // lh
    try expectReg(&m, 2, 0xFFFFFFFFFFFFFFFE);
    runWord(&m, encI(0x25, 1, 2, 0)); // lhu
    try expectReg(&m, 2, 0xFFFE);
    runWord(&m, encI(0x23, 1, 2, 0)); // lw
    try expectReg(&m, 2, 0xFFFFFFFFFFFEFDFC);
    runWord(&m, encI(0x27, 1, 2, 0)); // lwu
    try expectReg(&m, 2, 0xFFFEFDFC);
    runWord(&m, encI(0x37, 1, 2, 0)); // ld
    try expectReg(&m, 2, 0xFFFEFDFCFBFAF9F8);

    m.cpu.r[2] = 0xAABBCCDD;
    runWord(&m, encI(0x28, 1, 2, 0)); // sb
    try std.testing.expectEqual(@as(u8, 0xDD), m.rdram[0x2000]);
    m.cpu.r[2] = 0x1122;
    runWord(&m, encI(0x29, 1, 2, 2)); // sh
    try std.testing.expectEqual(@as(u8, 0x11), m.rdram[0x2002]);
    try std.testing.expectEqual(@as(u8, 0x22), m.rdram[0x2003]);
    m.cpu.r[2] = 0x01020304;
    runWord(&m, encI(0x2B, 1, 2, 0)); // sw
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0x02, 0x03, 0x04 }, m.rdram[0x2000..0x2004]);
    m.cpu.r[2] = 0x0102030405060708;
    runWord(&m, encI(0x3F, 1, 2, 0)); // sd
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 }, m.rdram[0x2000..0x2008]);

    m.cpu.r[2] = 0xAABBCCDD;
    m.cpu.link = 0x50;
    runWord(&m, encI(0x22, 1, 2, 1)); // lwl
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x020304DD);
    try std.testing.expectEqual(@as(?u32, 0x50), m.cpu.link);
    m.cpu.r[2] = 0xAABBCCDD;
    runWord(&m, encI(0x26, 1, 2, 1)); // lwr
    try expectReg(&m, 2, 0xFFFFFFFFAABB0102);

    m.cpu.r[2] = 0x1122334455667788;
    runWord(&m, encI(0x1A, 1, 2, 1)); // ldl
    try expectReg(&m, 2, 0x0203040506070888);
    m.cpu.r[2] = 0x1122334455667788;
    runWord(&m, encI(0x1B, 1, 2, 1)); // ldr
    try expectReg(&m, 2, 0x1122334455660102);

    std.mem.writeInt(u32, m.rdram[0x2000..][0..4], 0x01020304, .big);
    m.cpu.r[2] = 0xAABBCCDD;
    runWord(&m, encI(0x2A, 1, 2, 1)); // swl
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0xAA, 0xBB, 0xCC }, m.rdram[0x2000..0x2004]);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);

    std.mem.writeInt(u64, m.rdram[0x2000..][0..8], 0x0102030405060708, .big);
    m.cpu.r[2] = 0xAABBCCDDEEFF0011;
    m.cpu.link = 0x50;
    runWord(&m, encI(0x2C, 1, 2, 1)); // sdl
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00 }, m.rdram[0x2000..0x2008]);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);

    std.mem.writeInt(u32, m.rdram[0x2000..][0..4], 0x01020304, .big);
    m.cpu.r[2] = 0xAABBCCDD;
    runWord(&m, encI(0x2E, 1, 2, 1)); // swr
    try std.testing.expectEqualSlices(u8, &.{ 0xCC, 0xDD, 0x03, 0x04 }, m.rdram[0x2000..0x2004]);
    std.mem.writeInt(u64, m.rdram[0x2000..][0..8], 0x0102030405060708, .big);
    m.cpu.r[2] = 0xAABBCCDDEEFF0011;
    runWord(&m, encI(0x2D, 1, 2, 1)); // sdr
    try std.testing.expectEqualSlices(u8, &.{ 0x00, 0x11, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 }, m.rdram[0x2000..0x2008]);
}

test "delay slots, likely branches, and jumps" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 0xFFFFFFFFFFFFFFFF;
    m.cpu.r[5] = 1;

    const cases = [_]struct { word: u32, taken: bool }{
        .{ .word = encI(4, 1, 5, 2), .taken = false }, // beq
        .{ .word = encI(4, 1, 1, 2), .taken = true },
        .{ .word = encI(5, 1, 5, 2), .taken = true }, // bne
        .{ .word = encI(5, 1, 1, 2), .taken = false },
        .{ .word = encI(6, 1, 0, 2), .taken = true }, // blez (-1)
        .{ .word = encI(6, 5, 0, 2), .taken = false },
        .{ .word = encI(7, 5, 0, 2), .taken = true }, // bgtz
        .{ .word = encI(7, 1, 0, 2), .taken = false },
        .{ .word = encI(0x14, 1, 1, 2), .taken = true }, // beql
        .{ .word = encI(0x14, 1, 5, 2), .taken = false },
        .{ .word = encI(0x15, 1, 5, 2), .taken = true }, // bnel
        .{ .word = encI(0x15, 1, 1, 2), .taken = false },
        .{ .word = encI(0x16, 1, 0, 2), .taken = true }, // blezl
        .{ .word = encI(0x16, 5, 0, 2), .taken = false },
        .{ .word = encI(0x17, 5, 0, 2), .taken = true }, // bgtzl
        .{ .word = encI(0x17, 1, 0, 2), .taken = false },
        .{ .word = encI(1, 1, 0x00, 2), .taken = true }, // bltz
        .{ .word = encI(1, 5, 0x00, 2), .taken = false },
        .{ .word = encI(1, 5, 0x01, 2), .taken = true }, // bgez
        .{ .word = encI(1, 1, 0x01, 2), .taken = false },
        .{ .word = encI(1, 1, 0x02, 2), .taken = true }, // bltzl
        .{ .word = encI(1, 5, 0x02, 2), .taken = false },
        .{ .word = encI(1, 5, 0x03, 2), .taken = true }, // bgezl
        .{ .word = encI(1, 1, 0x03, 2), .taken = false },
        .{ .word = encI(1, 1, 0x10, 2), .taken = true }, // bltzal
        .{ .word = encI(1, 5, 0x10, 2), .taken = false },
        .{ .word = encI(1, 5, 0x11, 2), .taken = true }, // bgezal
        .{ .word = encI(1, 1, 0x11, 2), .taken = false },
        .{ .word = encI(1, 1, 0x12, 2), .taken = true }, // bltzall
        .{ .word = encI(1, 5, 0x12, 2), .taken = false },
        .{ .word = encI(1, 5, 0x13, 2), .taken = true }, // bgezall
        .{ .word = encI(1, 1, 0x13, 2), .taken = false },
    };
    for (cases) |case| {
        m.cpu.r[2] = 0;
        m.cpu.r[3] = 0;
        m.cpu.r[4] = 0;
        m.cpu.r[31] = 0;
        const program = [_]u32{
            case.word,
            encI(9, 0, 2, 1), // slot: r2 = 1
            encI(9, 0, 3, 1), // fallthrough: r3 = 1
            encI(9, 0, 4, 1), // target: r4 = 1
        };
        runProgram(&m, &program, 3);
        try std.testing.expect(!m.cpu.stopped);
        const op = case.word >> 26;
        const sub = (case.word >> 16) & 31;
        const likely = op == 0x14 or op == 0x15 or op == 0x16 or op == 0x17 or (op == 1 and (sub == 2 or sub == 3 or sub == 0x12 or sub == 0x13));
        const links = op == 1 and (sub == 0x10 or sub == 0x11 or sub == 0x12 or sub == 0x13);
        if (case.taken) {
            try expectReg(&m, 2, 1);
            try expectReg(&m, 3, 0);
            try expectReg(&m, 4, 1);
        } else if (likely) {
            try expectReg(&m, 2, 0);
            try expectReg(&m, 3, 1);
            try expectReg(&m, 4, 0);
        } else {
            try expectReg(&m, 2, 1);
            try expectReg(&m, 3, 1);
            try expectReg(&m, 4, 0);
        }
        try expectReg(&m, 31, if (links) 0x80001008 else 0);
    }

    m.cpu.r[6] = 0x8000100C;
    m.cpu.r[2] = 0;
    m.cpu.r[3] = 0;
    m.cpu.r[4] = 0;
    runProgram(&m, &.{
        encR(6, 0, 0, 0, 0x08), // jr r6
        encI(9, 0, 2, 1),
        encI(9, 0, 3, 1),
        encI(9, 0, 4, 1),
    }, 3);
    try expectReg(&m, 2, 1);
    try expectReg(&m, 3, 0);
    try expectReg(&m, 4, 1);

    m.cpu.r[7] = 0;
    runProgram(&m, &.{
        encR(6, 0, 7, 0, 0x09), // jalr r7, r6
        encI(9, 0, 2, 1),
        encI(9, 0, 3, 1),
        encI(9, 0, 4, 1),
    }, 3);
    try expectReg(&m, 7, 0x80001008);
    try expectReg(&m, 4, 1);

    const jal_index: u32 = (@as(u32, 0x80001010) >> 2) & 0x03FFFFFF;
    m.cpu.r[31] = 0;
    m.cpu.r[2] = 0;
    m.cpu.r[4] = 0;
    runProgram(&m, &.{
        encJ(3, jal_index), // jal 0x80001010
        encI(9, 0, 2, 7), // slot
        encI(9, 0, 3, 9), // skipped
        0,
        encI(9, 0, 4, 1),
    }, 3);
    try expectReg(&m, 31, 0x80001008);
    try expectReg(&m, 2, 7);
    try expectReg(&m, 3, 0);
    try expectReg(&m, 4, 1);

    m.cpu.r[31] = 0x55;
    m.cpu.r[2] = 0;
    runProgram(&m, &.{
        encJ(2, jal_index), // j
        encJ(3, 0), // jal in the slot
        encI(9, 0, 2, 1),
    }, 4);
    try std.testing.expect(m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x80001004), m.cpu.pc);
    try expectReg(&m, 31, 0x55);
    try expectReg(&m, 2, 0);
}

test "an untaken likely branch skips a faulting load" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 0x80002000;
    m.cpu.r[8] = 1;
    m.cpu.r[9] = 0x55;
    runProgram(&m, &.{
        encI(0x14, 8, 0, 0), // beql r8, r0 — not taken
        encI(0x23, 1, 9, 1), // lw r9, 1(r1) unaligned
        encI(9, 0, 4, 1), // addiu r4, r0, 1
    }, 3);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 9, 0x55);
    try expectReg(&m, 4, 1);
    try std.testing.expectEqual(@as(u64, 2), m.cpu.cop0.count);
}

test "reserved, break, trap, coprocessor, and unaligned encodings enter the handler" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[2] = 0x1111;
    m.cpu.link = 0x20;
    runProgram(&m, &.{
        encR(0, 0, 2, 0, 0x01),
        encI(9, 0, 3, 7),
    }, 1);
    try expectGeneral(&m, 10, 0x80001000);
    try expectReg(&m, 2, 0x1111);
    try expectReg(&m, 3, 0);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);

    m.cpu.cop0.status = 0;
    m.cpu.link = 0x20;
    runProgram(&m, &.{ 0x0000000D, encI(9, 0, 3, 1) }, 1); // break
    try expectGeneral(&m, 9, 0x80001000);
    try expectReg(&m, 3, 0);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);

    m.cpu.cop0.status = 0;
    m.cpu.r[2] = 0x1111;
    m.cpu.link = 0x20;
    runProgram(&m, &.{ encCop(0, 2, 7), encI(9, 0, 3, 1) }, 1); // mfc0 of an absent register
    try expectGeneral(&m, 10, 0x80001000);
    try expectReg(&m, 2, 0x1111);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);

    const cop1 = [_]u32{
        encI(0x31, 0, 2, 0), // lwc1
        encI(0x39, 0, 2, 0), // swc1
        encI(0x35, 0, 2, 0), // ldc1
        encI(0x3D, 0, 2, 0), // sdc1
        encI(0x11, 0, 0, 0), // cop1
    };
    for (cop1) |word| {
        m.cpu.cop0.status = 0;
        m.cpu.r[2] = 0x1111;
        m.cpu.link = 0x20;
        runProgram(&m, &.{word}, 1);
        try expectGeneral(&m, 11, 0x80001000);
        try expectReg(&m, 2, 0x1111);
        try std.testing.expectEqual(@as(u64, 1), (m.cpu.cop0.cause >> 28) & 3);
        try std.testing.expectEqual(@as(?u32, null), m.cpu.link);
    }

    m.cpu.cop0.status = 0;
    runProgram(&m, &.{encI(0x12, 0, 0, 0)}, 1); // cop2
    try expectGeneral(&m, 11, 0x80001000);
    try std.testing.expectEqual(@as(u64, 2), (m.cpu.cop0.cause >> 28) & 3);

    m.cpu.cop0.status = cop0_mod.Cop0.cu1;
    m.cpu.r[1] = 0x80000000;
    m.cpu.r[2] = 0x1111;
    runProgram(&m, &.{encI(0x31, 1, 2, 0)}, 1); // lwc1 f2, 0(r1)
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x1111);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop1.f[2] & 0xFFFFFFFF);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x80002000;
    m.cpu.r[2] = 0x55;
    runProgram(&m, &.{encI(0x23, 1, 2, 1)}, 1); // lw unaligned
    try expectGeneral(&m, 4, 0x80001000);
    try expectReg(&m, 2, 0x55);
    try std.testing.expectEqual(@as(u64, 0x80002001), m.cpu.cop0.bad_vaddr);

    m.cpu.cop0.status = 0;
    m.rdram[0x2000] = 0xAA;
    m.cpu.r[2] = 0x11223344;
    runProgram(&m, &.{encI(0x2B, 1, 2, 1)}, 1); // sw unaligned
    try expectGeneral(&m, 5, 0x80001000);
    try std.testing.expectEqual(@as(u8, 0xAA), m.rdram[0x2000]);
    try std.testing.expectEqual(@as(u64, 0x80002001), m.cpu.cop0.bad_vaddr);

    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0x84900000;
    m.cpu.r[2] = 0x55;
    runProgram(&m, &.{encI(0x23, 1, 2, 0)}, 1); // lw unmapped
    try std.testing.expect(m.cpu.stopped);
    try expectReg(&m, 2, 0x55);
    try std.testing.expectEqual(@as(u64, 0x80001000), m.cpu.pc);

    m.cpu.r[1] = 5;
    m.cpu.r[5] = 5;
    const firing = [_]u32{
        encR(1, 5, 0, 0, 0x30), // tge
        encR(1, 5, 0, 0, 0x31), // tgeu
        encR(1, 5, 0, 0, 0x34), // teq
        encI(1, 1, 0x08, 5), // tgei
        encI(1, 1, 0x09, 5), // tgeiu
        encI(1, 1, 0x0C, 5), // teqi
    };
    for (firing) |word| {
        m.cpu.cop0.status = 0;
        m.cpu.r[4] = 0;
        runProgram(&m, &.{ word, encI(9, 0, 4, 1) }, 1);
        try expectGeneral(&m, 13, 0x80001000);
        try expectReg(&m, 4, 0);
    }
    const quiet = [_]u32{
        encR(1, 5, 0, 0, 0x32), // tlt
        encR(1, 5, 0, 0, 0x33), // tltu
        encR(1, 5, 0, 0, 0x36), // tne
        encI(1, 1, 0x0A, 5), // tlti
        encI(1, 1, 0x0B, 5), // tltiu
        encI(1, 1, 0x0E, 5), // tnei
    };
    for (quiet) |word| {
        m.cpu.cop0.status = 0;
        m.cpu.r[4] = 0;
        runProgram(&m, &.{ word, encI(9, 0, 4, 1) }, 2);
        try std.testing.expect(!m.cpu.stopped);
        try expectReg(&m, 4, 1);
    }
}

test "a system call enters the general vector and eret returns" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u32, m.rdram[0x180..][0..4], 0x42000018, .big);
    runProgram(&m, &.{
        0x0000000C, // syscall
        encI(9, 0, 2, 1), // addiu r2, r0, 1
    }, 3);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 1);
    try std.testing.expectEqual(@as(u64, 0x80001008), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x80001004), m.cpu.cop0.epc);
    try std.testing.expectEqual(@as(u5, 8), m.cpu.cop0.excCode());
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.status & 2);
    try std.testing.expect(!m.cpu.cop0.branchDelay());
    try std.testing.expectEqual(@as(u64, 2), m.cpu.cop0.count);
}

test "a fault in the delay slot restarts at the branch" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 0x80002000;
    m.cpu.r[9] = 0x55;
    runProgram(&m, &.{
        encI(4, 0, 0, 1), // beq r0, r0, +1
        encI(0x23, 1, 9, 1), // lw r9, 1(r1)
        encI(9, 0, 4, 1),
    }, 2);
    try expectGeneral(&m, 4, 0x80001000);
    try std.testing.expect(m.cpu.cop0.branchDelay());
    try expectReg(&m, 9, 0x55);
    try std.testing.expectEqual(@as(u64, 0x80002001), m.cpu.cop0.bad_vaddr);
    try std.testing.expectEqual(@as(u64, 1), m.cpu.cop0.count);

    m.cpu.cop0 = .{};
    runProgram(&m, &.{
        encI(4, 0, 0, 1),
        0x0000000C, // syscall in the slot
        encI(9, 0, 2, 1),
    }, 2);
    try expectGeneral(&m, 8, 0x80001000);
    try std.testing.expect(m.cpu.cop0.branchDelay());
    try expectReg(&m, 2, 0);
}

test "the boot vector and error return follow status" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.status = 1 << 22;
    runProgram(&m, &.{0x0000000C}, 1);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(cop0_mod.Cop0.boot_vector, m.cpu.pc);
    try std.testing.expectEqual(@as(u5, 8), m.cpu.cop0.excCode());
    try std.testing.expectEqual(@as(u64, 0x80001004), m.cpu.cop0.epc);

    m.cpu.cop0 = .{};
    m.cpu.cop0.status = 4;
    m.cpu.cop0.error_epc = 0x80002000;
    m.cpu.cop0.epc = 0x80003000;
    m.cpu.cop0.cause = 1 << 31;
    runWord(&m, 0x42000018);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x80002000), m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.status & 6);
    try std.testing.expect(!m.cpu.cop0.branchDelay());

    m.cpu.cop0.status = 2;
    runWord(&m, 0x0000000C);
    try std.testing.expect(m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x80001000), m.cpu.pc);
}

test "reset values, prid, and stored coprocessor 0 registers" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.reset();
    try std.testing.expectEqual(cop0_mod.Cop0.status_reset, m.cpu.cop0.status);
    try std.testing.expectEqual(cop0_mod.Cop0.config_reset, m.cpu.cop0.config);
    runWord(&m, 0x0000000C);
    try std.testing.expect(m.cpu.stopped);
    try std.testing.expectEqual(cop0_mod.Cop0.status_reset, m.cpu.cop0.status);
    try std.testing.expectEqual(@as(u64, 0x80001000), m.cpu.pc);

    m.cpu.cop0.status = 0;
    runWord(&m, encCop(0, 2, 15)); // mfc0 r2, prid
    try expectReg(&m, 2, cop0_mod.Cop0.prid);
    m.cpu.r[3] = 0xFFFFFFFF;
    runWord(&m, encCop(4, 3, 15)); // mtc0 r3, prid
    runWord(&m, encCop(0, 2, 15));
    try expectReg(&m, 2, cop0_mod.Cop0.prid);

    m.cpu.r[2] = (1 << 23) | 1;
    runWord(&m, encCop(4, 2, 12)); // mtc0 r2, status
    runWord(&m, encCop(0, 3, 12)); // mfc0 r3, status
    try expectReg(&m, 3, 1);

    m.cpu.r[2] = 0xFFFFFFFFFFFFFFFF;
    runWord(&m, encCop(5, 2, 18)); // dmtc0 r2, watchlo
    runWord(&m, encCop(1, 3, 18)); // dmfc0 r3, watchlo
    try expectReg(&m, 3, 0xFFFFFFFFFFFFFFFF);

    m.cpu.cop0.cause |= 1 << 15;
    m.cpu.r[2] = 0x10;
    runWord(&m, encCop(4, 2, 11)); // mtc0 r2, compare
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.cause & (1 << 15));
    try std.testing.expectEqual(@as(u64, 0x10), m.cpu.cop0.compare);
}

fn installTimerHandler(m: *Machine) void {
    const handler = [_]u32{
        encI(9, 1, 1, 1), // addiu r1, r1, 1
        encCop(4, 0, 11), // mtc0 r0, compare
        0x42000018, // eret
    };
    for (handler, 0..) |word, index| {
        const at = 0x180 + index * 4;
        std.mem.writeInt(u32, m.rdram[at..][0..4], word, .big);
    }
}

test "the timer interrupts once when count reaches compare" {
    const nops: [8]u32 = @splat(0);
    {
        var m = try fresh();
        defer m.deinit();
        installTimerHandler(&m);
        m.cpu.cop0.compare = 3;
        m.cpu.cop0.status = 1 | (1 << 15);
        runProgram(&m, &nops, 4);
        try expectGeneral(&m, 0, 0x8000100C);
        try std.testing.expect(m.cpu.cop0.cause & (1 << 15) != 0);
        try std.testing.expectEqual(@as(u64, 3), m.cpu.cop0.count);
        try expectReg(&m, 1, 0);
        m.cpu.run(&m, 8);
        try std.testing.expect(!m.cpu.stopped);
        try expectReg(&m, 1, 1);
        try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.cause & (1 << 15));
        try std.testing.expect(m.cpu.pc != cop0_mod.Cop0.general_vector);
    }
    {
        var m = try fresh();
        defer m.deinit();
        installTimerHandler(&m);
        m.cpu.cop0.compare = 3;
        m.cpu.cop0.status = 1 << 15;
        runProgram(&m, &nops, 8);
        try std.testing.expect(!m.cpu.stopped);
        try expectReg(&m, 1, 0);
        try std.testing.expect(m.cpu.cop0.cause & (1 << 15) != 0);
        try std.testing.expectEqual(@as(u64, 0x80001020), m.cpu.pc);
        try std.testing.expectEqual(@as(u64, 8), m.cpu.cop0.count);
    }
}

test "the handler reads Cause with the RCP bit set and exception code 0" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u32, m.rdram[0x180..][0..4], encCop(0, 2, 13), .big);
    try std.testing.expect(m.write(.physical, 0x0430000C, .word, 1 << 7) == null);
    try std.testing.expect(m.write(.physical, 0x0440000C, .word, 2) == null);
    m.vi.line = 2;
    m.vi.publish(&m.mi, &m.cpu.cop0);
    m.cpu.cop0.status = 1 | (1 << 10);
    m.cpu.pc = 0x80001000;
    m.cpu.run(&m, 2);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expect(m.cpu.r[2] & (1 << 10) != 0);
    try std.testing.expectEqual(@as(u64, 0), (m.cpu.r[2] >> 2) & 31);
    try std.testing.expectEqual(@as(u5, 0), m.cpu.cop0.excCode());
    try std.testing.expect(m.write(.physical, 0x04400010, .word, 9) == null);
    try std.testing.expect(m.cpu.cop0.cause & (1 << 10) == 0);
    try std.testing.expectEqual(@as(u32, 2), m.vi.line);
}

test "an interrupt between a link load and its store fails the store" {
    var m = try fresh();
    defer m.deinit();
    installTimerHandler(&m);
    m.cpu.r[8] = 0x80002000;
    m.cpu.r[4] = 0x11;
    m.cpu.cop0.compare = 1;
    m.cpu.cop0.status = 1 | (1 << 15);
    std.mem.writeInt(u32, m.rdram[0x2000..][0..4], 7, .big);
    runProgram(&m, &.{
        encI(0x30, 8, 3, 0), // ll r3, 0(r8)
        encI(0x38, 8, 4, 0), // sc r4, 0(r8)
        encI(0x0D, 0, 4, 0x11), // ori r4, r0, 0x11
        encI(0x30, 8, 3, 0), // ll r3, 0(r8)
        encI(0x38, 8, 4, 0), // sc r4, 0(r8)
    }, 6);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 4, 0);
    try std.testing.expectEqual(@as(u32, 7), std.mem.readInt(u32, m.rdram[0x2000..][0..4], .big));
    m.cpu.run(&m, 3);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 4, 1);
    try std.testing.expectEqual(@as(u32, 0x11), std.mem.readInt(u32, m.rdram[0x2000..][0..4], .big));
}

test "a link store succeeds only while the record is intact" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 0x80002000;
    m.cpu.r[6] = 0xA0002000;
    m.cpu.r[2] = 0x11223344;
    runProgram(&m, &.{
        encI(0x30, 1, 3, 0), // ll r3, 0(r1)
        encI(0x38, 6, 2, 0), // sc r2, 0(r6) same physical address
    }, 2);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 1);
    try expectReg(&m, 3, 0);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);
    try std.testing.expectEqualSlices(u8, &.{ 0x11, 0x22, 0x33, 0x44 }, m.rdram[0x2000..0x2004]);

    m.cpu.r[2] = 0x99;
    runProgram(&m, &.{
        encI(0x30, 1, 3, 0), // ll
        encI(0x2B, 1, 0, 0), // sw r0, 0(r1) clears the link
        encI(0x38, 1, 2, 0), // sc
    }, 3);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, m.rdram[0x2000..0x2004]);

    std.mem.writeInt(u64, m.rdram[0x2000..][0..8], 0x0102030405060708, .big);
    m.cpu.r[2] = 0xAABBCCDDEEFF0011;
    runProgram(&m, &.{
        encI(0x34, 1, 3, 0), // lld
        encI(0x3C, 1, 2, 0), // scd
    }, 2);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 1);
    try expectReg(&m, 3, 0x0102030405060708);
    try std.testing.expectEqualSlices(u8, &.{ 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00, 0x11 }, m.rdram[0x2000..0x2008]);
}

test "a cartridge store leaves ROM alone and keeps running" {
    const allocator = std.testing.allocator;
    const cart = [_]u8{ 0x80, 0x37, 0x12, 0x40 };
    var m = try Machine.init(allocator, &cart, machine_mod.rdram_4mib);
    defer m.deinit();
    m.cpu.r[1] = 0xB0000000;
    m.cpu.r[2] = 0;
    m.cpu.link = 0x20;
    runProgram(&m, &.{encI(0x2B, 1, 2, 0)}, 1);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u8, 0x80), cart[0]);
    try std.testing.expectEqual(@as(?u32, null), m.cpu.link);
}

test "exit fixture pins registers, hi, lo, and the word at physical 0x1000" {
    var m = try fresh();
    defer m.deinit();
    // The taken branch skips the addiu that would set r9. The beql skips the unaligned lw.
    const program = [_]u32{
        encI(9, 0, 2, 5), // addiu r2, r0, 5
        encI(9, 0, 3, 7), // addiu r3, r0, 7
        encR(3, 2, 0, 0, 0x1A), // div r3, r2
        encR(0, 0, 4, 0, 0x12), // mflo r4
        encR(0, 0, 5, 0, 0x10), // mfhi r5
        encR(2, 3, 0, 0, 0x18), // mult r2, r3
        encR(0, 0, 6, 0, 0x12), // mflo r6
        encI(4, 6, 6, 2), // beq r6, r6, taken
        encI(9, 0, 7, 0x42), // addiu r7, r0, 0x42
        encI(9, 0, 9, 0x99), // skipped
        encI(9, 0, 8, 1), // addiu r8, r0, 1
        encI(0x0D, 0, 10, 0x8000), // ori r10, r0, 0x8000
        encR(0, 10, 10, 16, 0x38), // dsll r10, r10, 16
        encI(0x0D, 10, 10, 0x1200), // ori r10, r10, 0x1200
        encI(0x14, 8, 0, 0), // beql r8, r0
        encI(0x23, 10, 9, 1), // lw r9, 1(r10)
        encI(0x0D, 0, 11, 0x0102), // ori r11, r0, 0x0102
        encR(0, 11, 11, 16, 0x38), // dsll r11, r11, 16
        encI(0x0D, 11, 11, 0x0304), // ori r11, r11, 0x0304
        encR(0, 11, 11, 16, 0x38), // dsll r11, r11, 16
        encI(0x0D, 11, 11, 0x0506), // ori r11, r11, 0x0506
        encR(0, 11, 11, 16, 0x38), // dsll r11, r11, 16
        encI(0x0D, 11, 11, 0x0708), // ori r11, r11, 0x0708
        encI(0x3F, 10, 11, 0), // sd r11, 0(r10)
        encI(0x37, 10, 12, 0), // ld r12, 0(r10)
        encR(12, 0, 13, 0, 0x2D), // daddu r13, r12, r0
        encI(9, 0, 14, 1), // addiu r14, r0, 1
        encI(0x30, 10, 15, 0), // ll r15, 0(r10)
        encI(0x2B, 10, 0, 8), // sw r0, 8(r10)
        encI(0x38, 10, 14, 0), // sc r14, 0(r10)
        encI(0x0D, 0, 16, 0x8000), // ori r16, r0, 0x8000
        encR(0, 16, 16, 16, 0x38), // dsll r16, r16, 16
        encI(0x0D, 16, 16, 0x1000), // ori r16, r16, 0x1000
        encI(0x0F, 0, 17, 0xA1B2), // lui r17, 0xA1B2
        encI(0x0D, 17, 17, 0xC3D4), // ori r17, r17, 0xC3D4
        encI(0x2B, 16, 17, 0), // sw r17, 0(r16)
        encI(9, 0, 0, 99), // addiu r0, r0, 99
        encR(0, 0, 0, 0, 0x0F), // sync
        encI(0x2F, 0, 0, 0), // cache
        0, // nop
    };
    m.cpu.hi = 0x1111;
    m.cpu.lo = 0x2222;
    const retired: u32 = @intCast(program.len - 1);
    runProgram(&m, &program, retired);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u32, 0), m.cpu.count);
    try std.testing.expectEqual(@as(u64, 0x80001000) + program.len * 4, m.cpu.pc);

    var expected: [32]u64 = @splat(0);
    expected[2] = 5;
    expected[3] = 7;
    expected[4] = 1;
    expected[5] = 2;
    expected[6] = 35;
    expected[7] = 0x42;
    expected[8] = 1;
    expected[10] = 0x80001200;
    expected[11] = 0x0102030405060708;
    expected[12] = 0x0102030405060708;
    expected[13] = 0x0102030405060708;
    expected[15] = 0x01020304;
    expected[16] = 0x80001000;
    expected[17] = 0xFFFFFFFFA1B2C3D4;
    for (expected, 0..) |want, index| {
        if (m.cpu.r[index] != want) std.debug.print("r{d} got {x} want {x}\n", .{ index, m.cpu.r[index], want });
        try std.testing.expectEqual(want, m.cpu.r[index]);
    }
    try std.testing.expectEqual(@as(u64, 0), m.cpu.hi);
    try std.testing.expectEqual(@as(u64, 35), m.cpu.lo);
    switch (m.read(.physical, 0x1000, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA1B2C3D4), value),
        .fault => return error.UnexpectedFault,
    }
    switch (m.read(.physical, 0x1200, .double)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x0102030405060708), value),
        .fault => return error.UnexpectedFault,
    }
    switch (m.read(.physical, 0x1208, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.UnexpectedFault,
    }
}

fn kseg(high: u32) u32 {
    return encR(0, high, high, 16, 0x38); // dsll high, high, 16
}

test "a mapped page translates and the other tlb faults do not write" {
    var m = try fresh();
    defer m.deinit();
    const program = [_]u32{
        encI(0x0D, 0, 2, 6), // ori r2, r0, V|D
        encCop(4, 0, 5), // mtc0 r0, pagemask
        encCop(4, 0, 10), // mtc0 r0, entryhi
        encCop(4, 2, 2), // mtc0 r2, entrylo0
        encCop(4, 0, 3), // mtc0 r0, entrylo1
        encCop(4, 0, 0), // mtc0 r0, index
        0x42000002, // tlbwi
        encI(0x0D, 0, 1, 0x8000),
        kseg(1),
        encI(0x0D, 0, 3, 0xAB),
        encI(0x28, 1, 3, 0x100), // sb r3, 0x100(r1)
        encI(0x24, 0, 4, 0x100), // lbu r4, 0x100(r0)
    };
    runProgram(&m, &program, @intCast(program.len));
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 4, 0xAB);
    try std.testing.expectEqual(@as(u8, 0xAB), m.rdram[0x100]);

    m.cpu.cop0.status = 0;
    runProgram(&m, &.{encI(0x24, 0, 2, 0x2000)}, 1); // lbu miss
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x80000000), m.cpu.pc);
    try std.testing.expectEqual(@as(u5, 2), m.cpu.cop0.excCode());
    try std.testing.expectEqual(@as(u64, 0x2000), m.cpu.cop0.bad_vaddr);

    m.cpu.cop0 = .{};
    m.cpu.tlb = .{};
    m.cpu.cop0.entry_lo0 = 1;
    m.cpu.cop0.entry_lo1 = 1;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
    m.cpu.cop0.status = 0;
    runProgram(&m, &.{encI(0x24, 0, 2, 0)}, 1); // invalid
    try std.testing.expectEqual(cop0_mod.Cop0.general_vector, m.cpu.pc);
    try std.testing.expectEqual(@as(u5, 2), m.cpu.cop0.excCode());

    m.cpu.cop0 = .{};
    m.cpu.cop0.entry_lo0 = 3; // V|G, clean
    m.cpu.cop0.entry_lo1 = 1;
    m.cpu.cop0.entry_hi = 0;
    m.cpu.cop0.page_mask = 0;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
    m.rdram[0] = 0x5A;
    m.cpu.cop0.status = 0;
    m.cpu.r[3] = 0x11;
    runProgram(&m, &.{encI(0x28, 0, 3, 0)}, 1); // sb to a clean page
    try std.testing.expectEqual(cop0_mod.Cop0.general_vector, m.cpu.pc);
    try std.testing.expectEqual(@as(u5, 1), m.cpu.cop0.excCode());
    try std.testing.expectEqual(@as(u8, 0x5A), m.rdram[0]);
}

test "global entries hit and user mode cannot read kseg0" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.entry_hi = 1;
    m.cpu.cop0.entry_lo0 = 7; // V|D|G
    m.cpu.cop0.entry_lo1 = 1;
    m.cpu.cop0.page_mask = 0;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 4));
    m.rdram[0x40] = 0x7E;
    m.cpu.cop0.entry_hi = 2;
    m.cpu.cop0.status = 0;
    runProgram(&m, &.{encI(0x24, 0, 2, 0x40)}, 1);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x7E);

    const user = [_]u32{
        encI(0x0D, 0, 1, 0x8000),
        kseg(1),
        encI(0x24, 1, 2, 0), // lbu r2, 0(r1)
    };
    for (user, 0..) |word, index| {
        std.mem.writeInt(u32, m.rdram[index * 4 ..][0..4], word, .big);
    }
    m.cpu.cop0 = .{};
    m.cpu.tlb = .{};
    m.cpu.cop0.entry_lo0 = 7;
    m.cpu.cop0.entry_lo1 = 1;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
    m.cpu.cop0.status = 0x10;
    m.cpu.pc = 0;
    m.cpu.delay = null;
    m.cpu.stopped = false;
    m.cpu.r[2] = 0x55;
    m.cpu.run(&m, 3);
    try expectGeneral(&m, 4, 8);
    try expectReg(&m, 2, 0x55);
    try std.testing.expectEqual(@as(u64, 0x80000000), m.cpu.cop0.bad_vaddr);
}

test "a nested miss uses the general vector and xkphys is direct" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.status = 2;
    m.cpu.cop0.epc = 0x55;
    runProgram(&m, &.{encI(0x24, 0, 2, 0)}, 1);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(cop0_mod.Cop0.general_vector, m.cpu.pc);
    try std.testing.expectEqual(@as(u64, 0x55), m.cpu.cop0.epc);
    try std.testing.expectEqual(@as(u5, 2), m.cpu.cop0.excCode());

    m.cpu.cop0 = .{};
    m.cpu.cop0.status = 1 << 7;
    m.rdram[0x2200] = 0x3C;
    runProgram(&m, &.{
        encI(0x0D, 0, 1, 0x8000),
        encR(0, 1, 1, 16, 0x3C), // dsll32 r1, r1, 16
        encI(0x0D, 1, 1, 0x2200),
        encI(0x24, 1, 2, 0),
    }, 4);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x3C);

    m.cpu.cop0.status = 1 << 7;
    runProgram(&m, &.{
        encI(0x0D, 0, 1, 1),
        encR(0, 1, 1, 0, 0x3C), // dsll32 r1, r1, 0 → bit 32
        encI(0x24, 1, 2, 0),
    }, 3);
    try std.testing.expectEqual(@as(u64, 0x80000080), m.cpu.pc);
    try std.testing.expectEqual(@as(u5, 2), m.cpu.cop0.excCode());
}

test "a bad tlb write stops and random stays inside wired" {
    var m = try fresh();
    defer m.deinit();
    runProgram(&m, &.{
        encI(0x0D, 0, 2, 1),
        encCop(4, 2, 5), // page mask 1
        0x42000002,
    }, 3);
    try std.testing.expect(m.cpu.stopped);
    try std.testing.expect(!m.cpu.tlb.entries[0].present);

    m.cpu.stopped = false;
    m.cpu.cop0.status = 0;
    runProgram(&m, &.{
        encI(0x0D, 0, 2, 32),
        encCop(4, 2, 6), // wired
    }, 2);
    try std.testing.expect(m.cpu.stopped);

    m.cpu.cop0 = .{};
    m.cpu.stopped = false;
    m.cpu.cop0.random = 31;
    m.cpu.cop0.wired = 0;
    runProgram(&m, &.{0}, 1);
    try std.testing.expectEqual(@as(u64, 30), m.cpu.cop0.random);

    m.cpu.cop0.entry_hi = 0;
    m.cpu.cop0.entry_lo0 = 7;
    m.cpu.cop0.entry_lo1 = 1;
    m.cpu.cop0.page_mask = 0;
    m.cpu.cop0.index = 3;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 3));
    m.cpu.cop0.entry_hi = 0x2000;
    runWord(&m, 0x42000008); // tlbp miss
    try std.testing.expectEqual(@as(u64, 1) << 31, m.cpu.cop0.index);
    m.cpu.cop0.entry_hi = 0;
    runWord(&m, 0x42000008); // tlbp hit
    try std.testing.expectEqual(@as(u64, 3), m.cpu.cop0.index);
}

fn encFp(fmt: u32, ft: u32, fs: u32, fd: u32, funct: u32) u32 {
    return (0x11 << 26) | (fmt << 21) | (ft << 16) | (fs << 11) | (fd << 6) | funct;
}
fn encCop1(rs_: u32, rt_: u32, fs: u32) u32 {
    return (0x11 << 26) | (rs_ << 21) | (rt_ << 16) | (fs << 11);
}
fn encBc1(tf: u32, likely: u32, offset: u32) u32 {
    return (0x11 << 26) | (8 << 21) | (likely << 17) | (tf << 16) | (offset & 0xFFFF);
}

test "doubles add, divide, and keep a quiet nan" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.status = cop0_mod.Cop0.cu1 | (1 << 26);
    m.cpu.r[1] = 0x3FF0000000000000;
    m.cpu.r[2] = 0x4000000000000000;
    m.cpu.r[3] = 0x7FF8000000000000;
    runProgram(&m, &.{
        encCop1(5, 1, 0), // dmtc1 f0, r1
        encCop1(5, 2, 2),
        encCop1(5, 3, 8),
        encFp(17, 2, 0, 4, 0), // add.d f4, f0, f2
        encFp(17, 2, 0, 6, 3), // div.d f6, f0, f2
        encFp(17, 0, 8, 10, 0), // add.d f10, f8, f0
        encCop1(2, 4, 0), // cfc1 r4, fir
    }, 7);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u64, 0x4008000000000000), m.cpu.cop1.f[4]);
    try std.testing.expectEqual(@as(u64, 0x3FE0000000000000), m.cpu.cop1.f[6]);
    try std.testing.expectEqual(@as(u64, 0x7FF8000000000000), m.cpu.cop1.f[10]);
    try expectReg(&m, 4, cop1_mod.Cop1.fir);
}

test "a true bc1t runs its slot and an untaken bc1fl skips it" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.status = cop0_mod.Cop0.cu1 | (1 << 26);
    m.cpu.r[1] = 0x3FF0000000000000;
    m.cpu.r[2] = 0x4000000000000000;
    runProgram(&m, &.{
        encCop1(5, 1, 0),
        encCop1(5, 2, 2),
        encFp(17, 0, 0, 0, 50), // c.eq.d f0, f0
        encBc1(1, 0, 2), // bc1t, skip the fall-through
        encI(9, 0, 5, 1),
        encI(9, 0, 6, 1),
        encI(9, 0, 7, 1),
    }, 6);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 5, 1);
    try expectReg(&m, 6, 0);
    try expectReg(&m, 7, 1);

    m.cpu.r[5] = 0;
    m.cpu.r[6] = 0;
    runProgram(&m, &.{
        encFp(17, 0, 0, 0, 50), // c.eq.d true, so bc1fl is not taken
        encBc1(0, 1, 1), // bc1fl
        encI(9, 0, 5, 1),
        encI(9, 0, 6, 1),
    }, 4);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 5, 0);
    try expectReg(&m, 6, 1);
}

test "a denormal add is unimplemented and an odd single uses the pair" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.cop0.status = cop0_mod.Cop0.cu1 | (1 << 26);
    m.cpu.r[1] = 1;
    m.cpu.r[2] = 0x3FF0000000000000;
    m.cpu.cop1.fcsr = cop1_mod.Cop1.enable_e;
    m.cpu.cop1.f[14] = 0x55;
    runProgram(&m, &.{
        encCop1(5, 1, 12),
        encCop1(5, 2, 0),
        encFp(17, 0, 12, 14, 0), // add.d f14, f12, f0
    }, 3);
    try expectGeneral(&m, 15, 0x80001008);
    try std.testing.expectEqual(@as(u64, 0x55), m.cpu.cop1.f[14]);
    try std.testing.expect(m.cpu.cop1.fcsr & cop1_mod.Cop1.cause_e != 0);

    m.cpu.cop0.status = cop0_mod.Cop0.cu1;
    m.cpu.cop1 = .{};
    m.cpu.r[1] = 0x3F800000;
    runProgram(&m, &.{
        encCop1(4, 1, 1), // mtc1 f1, r1
        encCop1(0, 2, 1), // mfc1 r2, f1
    }, 2);
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x3F800000);
    try std.testing.expectEqual(@as(u64, 0x3F80000000000000), m.cpu.cop1.f[0]);
}

test "a sign-extended kernel address reaches the same physical byte" {
    var m = try fresh();
    defer m.deinit();
    m.cpu.r[1] = 0xFFFFFFFF80001000;
    m.cpu.r[2] = 0xAABBCCDD;
    runProgram(&m, &.{encI(0x2B, 1, 2, 0)}, 1);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqualSlices(u8, &.{ 0xAA, 0xBB, 0xCC, 0xDD }, m.rdram[0x1000..0x1004]);
}

test "a sign-extended kseg3 mapping hits the same virtual page" {
    var m = try fresh();
    defer m.deinit();
    // Paper Mario maps overlay pages at 0xE00xxxxx. MTC0 sign-extends that
    // EntryHi, and a 32-bit load uses the same sign-extended address.
    m.cpu.cop0.entry_hi = 0xFFFFFFFFE0000000;
    m.cpu.cop0.entry_lo0 = (2 << 6) | 7; // PA 0x2000, V|D|G
    m.cpu.cop0.entry_lo1 = 1;
    m.cpu.cop0.page_mask = 0;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
    m.rdram[0x2000] = 0x5A;
    m.cpu.cop0.status = 0;
    m.cpu.r[1] = 0xFFFFFFFFE0000000;
    runProgram(&m, &.{encI(0x24, 1, 2, 0)}, 1); // lbu r2, 0(r1)
    try std.testing.expect(!m.cpu.stopped);
    try expectReg(&m, 2, 0x5A);

    m.cpu.cop0.entry_hi = 0xFFFFFFFFE0000000;
    runWord(&m, 0x42000008); // tlbp
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.index);
}

fn runScalarTask() !u32 {
    var m = try fresh();
    defer m.deinit();
    // Data words 2 and 3, then the five scalar words, then status 0x101, then a poll for break.
    const program = [_]u32{
        encI(0x0F, 0, 1, 0xA400),
        encI(9, 0, 2, 2),
        encI(0x2B, 1, 2, 0),
        encI(9, 0, 2, 3),
        encI(0x2B, 1, 2, 4),
        encI(9, 1, 6, 0x1000),
        encI(0x0F, 0, 2, 0x8C01),
        encI(0x0D, 2, 2, 0),
        encI(0x2B, 6, 2, 0),
        encI(0x0F, 0, 2, 0x8C02),
        encI(0x0D, 2, 2, 4),
        encI(0x2B, 6, 2, 4),
        encI(0x0F, 0, 2, 0x0022),
        encI(0x0D, 2, 2, 0x1821),
        encI(0x2B, 6, 2, 8),
        encI(0x0F, 0, 2, 0xAC03),
        encI(0x0D, 2, 2, 8),
        encI(0x2B, 6, 2, 12),
        encI(9, 0, 2, 0xD),
        encI(0x2B, 6, 2, 16),
        encI(0x0F, 0, 3, 0xA404),
        encI(0x0D, 3, 3, 0x10),
        encI(9, 0, 2, 0x101),
        encI(0x2B, 3, 2, 0),
        encI(0x23, 3, 4, 0),
        encI(0x0C, 4, 4, 2),
        encI(4, 4, 0, 0xFFFD),
        0,
        encI(0x23, 1, 5, 8),
    };
    runProgram(&m, &program, 64);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expect(m.rsp.halted and m.rsp.broke);
    try std.testing.expect(m.mi.pending & @import("../bus/mi.zig").Mi.sp_bit != 0);
    try std.testing.expectEqual(@as(usize, 0), m.rdp.commands.items.len);
    try std.testing.expectEqual(@as(u64, 5), m.cpu.r[5]);
    return std.mem.readInt(u32, m.rsp.dmem[8..12], .big);
}

test "the main processor starts the scalar task and sees the break" {
    try std.testing.expectEqual(@as(u32, 5), try runScalarTask());
    try std.testing.expectEqual(@as(u32, 5), try runScalarTask());
}

test "schoolbook multiply returns the high half" {
    const full = multiply128(0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), full.hi);
    try std.testing.expectEqual(@as(u64, 1), full.lo);
    const wide = multiply128(0x100000000, 0x100000000);
    try std.testing.expectEqual(@as(u64, 1), wide.hi);
    try std.testing.expectEqual(@as(u64, 0), wide.lo);
    const negative = multiplySigned(0xFFFFFFFFFFFFFFFF, 2);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFF), negative.hi);
    try std.testing.expectEqual(@as(u64, 0xFFFFFFFFFFFFFFFE), negative.lo);
    const mins = multiplySigned(0x8000000000000000, 0x8000000000000000);
    try std.testing.expectEqual(@as(u64, 0x4000000000000000), mins.hi);
    try std.testing.expectEqual(@as(u64, 0), mins.lo);
}

/// Run the same program one instruction at a time and in bursts of `chunk`, and compare everything the program can see.
fn expectBurstMatches(program: []const u32, compare: u32, chunk: u32, total: u32) !void {
    var slow = try fresh();
    defer slow.deinit();
    var fast = try fresh();
    defer fast.deinit();
    for ([_]*Machine{ &slow, &fast }) |m| {
        installTimerHandler(m);
        for (program, 0..) |word, index| std.mem.writeInt(u32, m.rdram[0x1000 + index * 4 ..][0..4], word, .big);
        m.cpu.pc = 0x80001000;
        m.cpu.cop0.status = 1 | (1 << 15);
        m.cpu.cop0.compare = compare;
        m.cpu.cop0.wired = 5;
        m.cpu.r[16] = 40;
        m.cpu.r[17] = 0x80002000;
    }
    var done: u32 = 0;
    while (done < total) {
        const want = @min(chunk, total - done);
        var ran: u32 = 0;
        while (ran < want) ran += fast.cpu.burst(&fast, want - ran);
        while (slow.cpu.cop0.count < fast.cpu.cop0.count) slow.cpu.run(&slow, 1);
        done += want;
        try std.testing.expectEqual(slow.cpu.cop0, fast.cpu.cop0);
        try std.testing.expectEqualSlices(u64, &slow.cpu.r, &fast.cpu.r);
        try std.testing.expectEqual(slow.cpu.pc, fast.cpu.pc);
        try std.testing.expectEqual(slow.cpu.delay, fast.cpu.delay);
        try std.testing.expectEqual(slow.cpu.link, fast.cpu.link);
    }
    try std.testing.expectEqualSlices(u8, slow.rdram, fast.rdram);
}

test "a burst matches single steps through loops, slots, and the timer" {
    const count_up = [_]u32{
        encI(9, 0, 3, 0), // addiu r3, r0, 0
        encI(9, 3, 3, 1), // addiu r3, r3, 1
        encR(3, 16, 2, 0, 0x2A), // slt r2, r3, r16
        encI(0x15, 2, 0, 0xFFFE), // bnel r2, r0, -2
        encI(9, 3, 3, 1), // addiu r3, r3, 1
        encI(0x2B, 17, 3, 0), // sw r3, 0(r17)
        encI(0x23, 17, 4, 0), // lw r4, 0(r17)
        encI(4, 0, 0, 0xFFF8), // beq r0, r0, start
        encR(5, 4, 5, 0, 0x21), // addu r5, r5, r4
    };
    const wait = [_]u32{
        encI(9, 6, 6, 1), // addiu r6, r6, 1
        encI(4, 0, 0, 0xFFFF), // beq r0, r0, self
        0,
    };
    for ([_]u32{ 1, 2, 3, 7, 32, 500 }) |chunk| {
        for ([_]u32{ 50, 51, 52, 53 }) |compare| {
            try expectBurstMatches(&count_up, compare, chunk, 700);
            try expectBurstMatches(&wait, compare, chunk, 200);
        }
    }
}

fn mapRam(m: *Machine, vpn: u64, phys: u32) !void {
    m.cpu.cop0.page_mask = 0;
    m.cpu.cop0.entry_hi = vpn;
    m.cpu.cop0.entry_lo0 = ((phys >> 12) << 6) | 7;
    m.cpu.cop0.entry_lo1 = 1;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
}

test "a mapped page uses the same quiet burst as kseg0" {
    const wait = [_]u32{
        encI(9, 6, 6, 1), // addiu r6, r6, 1
        encI(4, 0, 0, 0xFFFF), // beq r0, r0, self
        0,
        encI(0x2B, 17, 6, 0), // sw r6, 0(r17)
        encI(0x23, 17, 4, 0), // lw r4, 0(r17)
        encI(4, 0, 0, 0xFFFB), // beq r0, r0, start
        0,
    };
    var slow = try fresh();
    defer slow.deinit();
    var fast = try fresh();
    defer fast.deinit();
    for ([_]*Machine{ &slow, &fast }) |m| {
        installTimerHandler(m);
        try mapRam(m, 0x70000000, 0x1000);
        for (wait, 0..) |word, index| std.mem.writeInt(u32, m.rdram[0x1000 + index * 4 ..][0..4], word, .big);
        m.cpu.pc = 0x70000000;
        m.cpu.cop0.status = 1 | (1 << 15);
        m.cpu.cop0.compare = 80;
        m.cpu.r[17] = 0x80002000;
    }
    var ran: u32 = 0;
    while (ran < 400) ran += fast.cpu.burst(&fast, 400 - ran);
    while (slow.cpu.cop0.count < fast.cpu.cop0.count) slow.cpu.run(&slow, 1);
    try std.testing.expectEqual(slow.cpu.cop0, fast.cpu.cop0);
    try std.testing.expectEqualSlices(u64, &slow.cpu.r, &fast.cpu.r);
    try std.testing.expectEqual(slow.cpu.pc, fast.cpu.pc);
    try std.testing.expectEqualSlices(u8, slow.rdram, fast.rdram);
    try std.testing.expect(fast.cpu.r[6] != 0);

    var clean = try fresh();
    defer clean.deinit();
    try mapRam(&clean, 0x70000000, 0x1000);
    clean.cpu.cop0.entry_hi = 0x70002000;
    clean.cpu.cop0.entry_lo0 = ((@as(u32, 0x2000) >> 12) << 6) | 3; // V|G, clean
    clean.cpu.cop0.entry_lo1 = 1;
    try std.testing.expect(clean.cpu.tlb.write(&clean.cpu.cop0, 1));
    std.mem.writeInt(u32, clean.rdram[0x1000..][0..4], encI(0x2B, 17, 6, 0), .big); // sw r6, 0(r17)
    clean.cpu.pc = 0x70000000;
    clean.cpu.cop0.status = 0;
    clean.cpu.r[17] = 0x70002000;
    clean.cpu.r[6] = 0x11;
    clean.rdram[0x2000] = 0x5A;
    _ = clean.cpu.burst(&clean, 1);
    try std.testing.expectEqual(@as(u8, 0x5A), clean.rdram[0x2000]);
    try std.testing.expectEqual(@as(u5, 1), clean.cpu.cop0.excCode());
}

test "a rewritten mapped page is fetched from the new physical address" {
    var m = try fresh();
    defer m.deinit();
    try mapRam(&m, 0x70000000, 0x1000);
    std.mem.writeInt(u32, m.rdram[0x1000..][0..4], encI(9, 0, 2, 1), .big); // addiu r2, r0, 1
    std.mem.writeInt(u32, m.rdram[0x1004..][0..4], 0, .big);
    m.cpu.pc = 0x70000000;
    m.cpu.cop0.status = 0;
    m.cpu.run(&m, 1);
    try std.testing.expectEqual(@as(u64, 1), m.cpu.r[2]);

    m.cpu.cop0.page_mask = 0;
    m.cpu.cop0.entry_hi = 0x70000000;
    m.cpu.cop0.entry_lo0 = ((@as(u32, 0x2000) >> 12) << 6) | 7;
    m.cpu.cop0.entry_lo1 = 1;
    try std.testing.expect(m.cpu.tlb.write(&m.cpu.cop0, 0));
    std.mem.writeInt(u32, m.rdram[0x2000..][0..4], encI(9, 0, 2, 2), .big); // addiu r2, r0, 2
    std.mem.writeInt(u32, m.rdram[0x2004..][0..4], 0, .big);
    m.cpu.pc = 0x70000000;
    m.cpu.run(&m, 1);
    try std.testing.expectEqual(@as(u64, 2), m.cpu.r[2]);
}

test "many retires at once leave the same Count and Random" {
    for ([_]u64{ 0, 5, 30, 31 }) |wired| {
        for ([_]u64{ 0, 4, 5, 17, 31 }) |random| {
            for ([_]u32{ 0, 1, 2, 26, 27, 33, 100 }) |retires| {
                var one = cop0_mod.Cop0{ .count = 0xFFFFFFF0, .compare = 0x8000, .wired = wired, .random = random };
                var many = one;
                for (0..retires) |_| one.retire();
                many.retireMany(retires);
                try std.testing.expectEqual(one, many);
            }
        }
    }
}
