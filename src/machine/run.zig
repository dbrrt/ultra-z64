//! Boot a cartridge and run until a vertical blank or the instruction budget.

const std = @import("std");
const boot_mod = @import("../cart/boot.zig");
const machine_mod = @import("machine.zig");
const vi_mod = @import("../video/vi.zig");

pub const Rgba = vi_mod.Rgba;

pub const Pad = struct {
    buttons: u16 = 0,
    x: i8 = 0,
    y: i8 = 0,
};

/// The command shows frames and reads the pad. The library does not open a window.
pub const Host = struct {
    ptr: *anyopaque,
    /// Return false to stop the run. Empty frames may be skipped by the host.
    show: *const fn (ptr: *anyopaque, pixels: []const Rgba, width: u32, height: u32) bool,
    pad: *const fn (ptr: *anyopaque) Pad,
    /// Big-endian 16-bit stereo just copied from the cartridge. Null leaves the samples queued in the machine.
    audio: ?*const fn (ptr: *anyopaque, samples: []const u8, period: u32) void = null,
};

pub const Outcome = struct {
    pixels: []Rgba,
    width: u32,
    height: u32,
    retired: u32,
    /// True when the CPU halted on a denied or unmapped access before the budget ended.
    stopped: bool = false,
    /// PC at the stop. Meaningful when `stopped` is true.
    pc: u64 = 0,

    pub fn deinit(self: *Outcome, allocator: std.mem.Allocator) void {
        allocator.free(self.pixels);
        self.pixels = &.{};
    }
};

pub fn launch(
    allocator: std.mem.Allocator,
    image: []const u8,
    identity: u32,
    video: boot_mod.Video,
    memory: u32,
    blanks: ?u32,
    instructions: ?u32,
) !Outcome {
    return watch(allocator, image, identity, video, memory, blanks, instructions, null);
}

pub fn watch(
    allocator: std.mem.Allocator,
    image: []const u8,
    identity: u32,
    video: boot_mod.Video,
    memory: u32,
    blanks: ?u32,
    instructions: ?u32,
    host: ?Host,
) !Outcome {
    if (blanks == null and instructions == null) return error.NoBudget;
    var machine = try machine_mod.Machine.init(allocator, image, memory);
    defer machine.deinit();
    try boot_mod.boot(&machine, image, identity, video);
    const audio = try allocator.alloc(u8, 512 * 1024);
    defer allocator.free(audio);
    machine.ai.samples = audio;

    var pixels: []Rgba = &.{};
    errdefer allocator.free(pixels);
    var width: u32 = 0;
    var height: u32 = 0;
    var retired: u32 = 0;
    var into_line: u32 = 0;
    var seen: u32 = 0;
    const want = blanks orelse std.math.maxInt(u32);
    while (seen < want and (instructions == null or retired < instructions.?)) {
        if (machine.cpu.stopped) break;
        shedAudio(&machine);
        const before = machine.cpu.cop0.count;
        machine.cpu.run(&machine, 1);
        if (!machine.rsp.halted and !machine.cpu.stopped) {
            if (!machine.rsp.pullAhead(machine.rdram, &machine.mi, &machine.rdp, 16)) machine.cpu.stopped = true;
            machine.mi.sync(&machine.cpu.cop0);
        }
        if (machine.cpu.cop0.count == before) continue;
        retired += 1;
        into_line += 1;
        if (into_line < vi_mod.Vi.lineInstructions(machine.vi.vsync) or machine.vi.vsync == 0) continue;
        into_line = 0;
        machine.vi.line += 1;
        if (machine.vi.vsync != 0 and machine.vi.line >= machine.vi.vsync) {
            machine.vi.line = 0;
            seen += 1;
            if (seen == 800 or seen == 1200 or seen == 1500 or seen == 2000 or seen == 2500 or seen == 3000) {
                std.debug.print(
                    "frame={d} pc={x} stop={} cmp={x} count={x} cause={x} sr={x} mi_p={x} mi_m={x} vi_w={d} vsync={d} intr={d} origin={x} vrange={x} rsp_halt={} pi={x} si={x}\n",
                    .{
                        seen,
                        machine.cpu.pc,
                        machine.cpu.stopped,
                        machine.cpu.cop0.compare,
                        machine.cpu.cop0.count,
                        machine.cpu.cop0.cause,
                        machine.cpu.cop0.status,
                        machine.mi.pending,
                        machine.mi.mask,
                        machine.vi.width,
                        machine.vi.vsync,
                        machine.vi.interrupt,
                        machine.vi.origin,
                        machine.vi.vrange,
                        machine.rsp.halted,
                        machine.pi.status,
                        machine.si.status,
                    },
                );
            }
            if (host) |live| feedAudio(&machine, live);
            const geo = machine.vi.geometry() catch {
                width = 0;
                height = 0;
                allocator.free(pixels);
                pixels = &.{};
                continue;
            };
            if (geo.width == 0) {
                width = 0;
                height = 0;
                allocator.free(pixels);
                pixels = &.{};
            } else {
                const count = geo.width * geo.height;
                const next = try allocator.alloc(Rgba, count);
                _ = machine.vi.present(machine.rdram, next) catch {
                    allocator.free(next);
                    width = 0;
                    height = 0;
                    allocator.free(pixels);
                    pixels = &.{};
                    continue;
                };
                allocator.free(pixels);
                pixels = next;
                width = geo.width;
                height = geo.height;
                if (host) |live| {
                    const held = live.pad(live.ptr);
                    machine.si.ports[0] = .{
                        .present = true,
                        .buttons = held.buttons,
                        .x = held.x,
                        .y = held.y,
                    };
                    if (!live.show(live.ptr, pixels, width, height)) break;
                }
            }
        }
        machine.vi.publish(&machine.mi, &machine.cpu.cop0);
    }
    return .{
        .pixels = pixels,
        .width = width,
        .height = height,
        .retired = retired,
        .stopped = machine.cpu.stopped,
        .pc = machine.cpu.pc,
    };
}

fn feedAudio(machine: *machine_mod.Machine, live: Host) void {
    const hear = live.audio orelse return;
    const n = machine.ai.used & ~@as(usize, 3);
    if (n == 0) return;
    hear(live.ptr, machine.ai.samples[0..n], machine.ai.period);
    const rest = machine.ai.used - n;
    if (rest != 0) std.mem.copyForwards(u8, machine.ai.samples[0..rest], machine.ai.samples[n..][0..rest]);
    machine.ai.used = rest;
}

fn shedAudio(machine: *machine_mod.Machine) void {
    const cap = machine.ai.samples.len;
    if (cap == 0 or machine.ai.used <= cap / 2) return;
    var drop = machine.ai.used / 2;
    drop &= ~@as(usize, 3);
    if (drop == 0) return;
    const used = machine.ai.used;
    std.mem.copyForwards(u8, machine.ai.samples[0 .. used - drop], machine.ai.samples[drop..used]);
    machine.ai.used -= drop;
}

pub fn rectangleImage(allocator: std.mem.Allocator) ![]u8 {
    var program: [80]u32 = undefined;
    const len = emitRectangle(&program);
    return programImage(allocator, program[0..len]);
}

/// A cartridge that loads from the permanent unknown address and stops the CPU.
pub fn stopImage(allocator: std.mem.Allocator) ![]u8 {
    var program: [2]u32 = .{
        opI(0x0F, 0, 8, 0xA490), // lui t0, 0xA490 → phys 0x04900000
        lw(9, 8, 0), // lw t1, 0(t0)
    };
    return programImage(allocator, &program);
}

fn programImage(allocator: std.mem.Allocator, program: []const u32) ![]u8 {
    const bytes = 0x1000 + program.len * 4;
    const image = try allocator.alloc(u8, bytes);
    @memset(image, 0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    for (program, 0..) |word, index| {
        std.mem.writeInt(u32, image[0x1000 + index * 4 ..][0..4], word, .big);
    }
    return image;
}

fn emitRectangle(out: *[80]u32) usize {
    var n: usize = 0;
    const add = struct {
        fn put(dst: *[80]u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.put;
    add(out, &n, ori(1, 0xA440));
    add(out, &n, dsll(1, 1, 16));
    add(out, &n, ori(2, 2));
    add(out, &n, sw(2, 1, 0));
    add(out, &n, ori(2, 0x0010));
    add(out, &n, dsll(2, 2, 16));
    add(out, &n, sw(2, 1, 4));
    add(out, &n, ori(2, 8));
    add(out, &n, sw(2, 1, 8));
    add(out, &n, ori(2, 32));
    add(out, &n, sw(2, 1, 0x18));
    add(out, &n, ori(2, 16));
    add(out, &n, sw(2, 1, 0x28));
    add(out, &n, ori(2, 0x400));
    add(out, &n, sw(2, 1, 0x30));
    add(out, &n, sw(2, 1, 0x34));
    add(out, &n, ori(3, 0x8010));
    add(out, &n, dsll(3, 3, 16));
    add(out, &n, ori(4, 0xF800));
    add(out, &n, ori(5, 8));
    add(out, &n, sh(4, 3, 0));
    add(out, &n, daddiu(3, 3, 2));
    add(out, &n, addiu(5, 5, -1));
    add(out, &n, bne(5, 0, -4));
    add(out, &n, nop());
    add(out, &n, ori(4, 0x07C0));
    add(out, &n, ori(5, 56));
    add(out, &n, sh(4, 3, 0));
    add(out, &n, daddiu(3, 3, 2));
    add(out, &n, addiu(5, 5, -1));
    add(out, &n, bne(5, 0, -4));
    add(out, &n, nop());
    add(out, &n, lw(6, 1, 0x10));
    add(out, &n, beq(6, 0, -2));
    add(out, &n, nop());
    add(out, &n, lw(6, 1, 0x10));
    add(out, &n, bne(6, 0, -2));
    add(out, &n, nop());
    return n;
}

fn opI(op: u32, rs: u32, rt: u32, imm: i32) u32 {
    return (op << 26) | (rs << 21) | (rt << 16) | (@as(u32, @bitCast(imm)) & 0xFFFF);
}
fn ori(rt: u32, imm: i32) u32 {
    return opI(0x0D, 0, rt, imm);
}
fn dsll(rd: u32, rt: u32, sa: u32) u32 {
    return (rt << 16) | (rd << 11) | (sa << 6) | 0x38;
}
fn sw(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x2B, rs, rt, imm);
}
fn sh(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x29, rs, rt, imm);
}
fn lw(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x23, rs, rt, imm);
}
fn addiu(rt: u32, rs: u32, imm: i32) u32 {
    return opI(9, rs, rt, imm);
}
fn daddiu(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x19, rs, rt, imm);
}
fn bne(rs: u32, rt: u32, imm: i32) u32 {
    return opI(5, rs, rt, imm);
}
fn beq(rs: u32, rt: u32, imm: i32) u32 {
    return opI(4, rs, rt, imm);
}
fn nop() u32 {
    return 0;
}
fn oriRs(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x0D, rs, rt, imm);
}
fn rspLui(rt: u32, imm: u32) u32 {
    return (0x0F << 26) | (rt << 16) | (imm & 0xFFFF);
}
fn rspOri(rt: u32, rs: u32, imm: u32) u32 {
    return (0x0D << 26) | (rs << 21) | (rt << 16) | (imm & 0xFFFF);
}
fn rspSw(rt: u32, rs: u32, imm: i32) u32 {
    return opI(0x2B, rs, rt, imm);
}
fn rspAddiu(rt: u32, rs: u32, imm: i32) u32 {
    return opI(9, rs, rt, imm);
}
fn rspMtc0(rt: u32, rd: u32) u32 {
    return (0x10 << 26) | (4 << 21) | (rt << 16) | (rd << 11);
}

fn rspFillProgram(out: []u32) usize {
    var n: usize = 0;
    const put = struct {
        fn add(dst: []u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.add;
    // Five fill commands, high word then low word, in data memory.
    put(out, &n, rspLui(1, 0x2F30));
    put(out, &n, rspSw(1, 0, 0));
    put(out, &n, rspSw(0, 0, 4));
    put(out, &n, rspLui(1, 0x2D00));
    put(out, &n, rspSw(1, 0, 8));
    put(out, &n, rspLui(1, 0x0001));
    put(out, &n, rspOri(1, 1, 0xC020));
    put(out, &n, rspSw(1, 0, 12));
    put(out, &n, rspLui(1, 0x3F10));
    put(out, &n, rspOri(1, 1, 0x0007));
    put(out, &n, rspSw(1, 0, 16));
    put(out, &n, rspAddiu(1, 0, 0x1000));
    put(out, &n, rspSw(1, 0, 20));
    put(out, &n, rspLui(1, 0x3700));
    put(out, &n, rspSw(1, 0, 24));
    put(out, &n, rspLui(1, 0xF800));
    put(out, &n, rspOri(1, 1, 0xF800));
    put(out, &n, rspSw(1, 0, 28));
    put(out, &n, rspLui(1, 0x3601));
    put(out, &n, rspOri(1, 1, 0xC01C));
    put(out, &n, rspSw(1, 0, 32));
    put(out, &n, rspSw(0, 0, 36));
    put(out, &n, rspAddiu(2, 0, 2));
    put(out, &n, rspMtc0(2, 11));
    put(out, &n, rspMtc0(0, 8));
    put(out, &n, rspAddiu(2, 0, 40));
    put(out, &n, rspMtc0(2, 9));
    put(out, &n, 0x0000000D);
    return n;
}

fn rspWord(out: []u32, n: *usize, at: i32, hi: u32, lo: u32) void {
    const put = struct {
        fn add(dst: []u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.add;
    put(out, n, rspLui(1, hi >> 16));
    if (hi & 0xFFFF != 0) put(out, n, rspOri(1, 1, hi & 0xFFFF));
    put(out, n, rspSw(1, 0, at));
    if (lo == 0) {
        put(out, n, rspSw(0, 0, at + 4));
    } else {
        put(out, n, rspLui(1, lo >> 16));
        if (lo & 0xFFFF != 0) put(out, n, rspOri(1, 1, lo & 0xFFFF));
        put(out, n, rspSw(1, 0, at + 4));
    }
}

fn rspTexProgram(out: []u32, extract: bool) usize {
    var n: usize = 0;
    const put = struct {
        fn add(dst: []u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.add;
    if (extract) put(out, &n, (0x12 << 26) | (1 << 25) | 0x33);
    put(out, &n, rspAddiu(1, 0, 7));
    put(out, &n, rspAddiu(2, 0, 3));
    put(out, &n, 0x00220018); // mult r1, r2
    put(out, &n, 0x00001812); // mflo r3
    put(out, &n, 0x50630001); // beql r3, r3, +1
    put(out, &n, rspAddiu(4, 0, 1));
    put(out, &n, rspLui(5, 0x2F00));
    put(out, &n, 0xA8050000); // swl r5, 0(r0)
    put(out, &n, rspSw(0, 0, 4));
    rspWord(out, &n, 8, 0x2D000000, 0x0001C004);
    rspWord(out, &n, 16, 0x3F100007, 0x00001000);
    rspWord(out, &n, 24, 0x3D100003, 0x00000C00);
    rspWord(out, &n, 32, 0x35100200, 0);
    rspWord(out, &n, 40, 0x33000000, 0x00003000);
    rspWord(out, &n, 48, 0x2400C000, 0);
    rspWord(out, &n, 56, 0, 0x10000400);
    put(out, &n, rspAddiu(2, 0, 2));
    put(out, &n, rspMtc0(2, 11));
    put(out, &n, rspMtc0(0, 8));
    put(out, &n, rspAddiu(2, 0, 64));
    put(out, &n, rspMtc0(2, 9));
    put(out, &n, 0x0000000D);
    return n;
}

pub fn rspPackImage(allocator: std.mem.Allocator) ![]u8 {
    var rsp_buf: [80]u32 = undefined;
    const rsp_len = rspTexProgram(&rsp_buf, true);
    return rspHostImage(allocator, rsp_buf[0..rsp_len]);
}

pub fn rspTexImage(allocator: std.mem.Allocator) ![]u8 {
    var rsp_buf: [80]u32 = undefined;
    const rsp_len = rspTexProgram(&rsp_buf, false);
    return rspHostImage(allocator, rsp_buf[0..rsp_len]);
}

fn rspHostImage(allocator: std.mem.Allocator, rsp_words: []const u32) ![]u8 {
    const rsp_len = rsp_words.len;
    var rsp_buf: [80]u32 = undefined;
    @memcpy(rsp_buf[0..rsp_len], rsp_words);
    var program: [512]u32 = undefined;
    var n: usize = 0;
    const add = struct {
        fn put(dst: *[512]u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.put;
    add(&program, &n, ori(1, 0xA400));
    add(&program, &n, dsll(1, 1, 16));
    add(&program, &n, daddiu(1, 1, 0x1000));
    for (rsp_buf[0..rsp_len], 0..) |word, index| {
        const hi: i32 = @intCast(word >> 16);
        const lo: i32 = @intCast(word & 0xFFFF);
        add(&program, &n, ori(2, hi));
        add(&program, &n, dsll(2, 2, 16));
        add(&program, &n, oriRs(2, 2, lo));
        add(&program, &n, sw(2, 1, @intCast(index * 4)));
    }
    add(&program, &n, ori(3, 0xA404));
    add(&program, &n, dsll(3, 3, 16));
    add(&program, &n, daddiu(3, 3, 0x10));
    add(&program, &n, ori(2, 1));
    add(&program, &n, sw(2, 3, 0));
    add(&program, &n, ori(4, 0xA440));
    add(&program, &n, dsll(4, 4, 16));
    add(&program, &n, ori(2, 2));
    add(&program, &n, sw(2, 4, 0));
    add(&program, &n, ori(2, 0x1000));
    add(&program, &n, sw(2, 4, 4));
    add(&program, &n, ori(2, 8));
    add(&program, &n, sw(2, 4, 8));
    add(&program, &n, ori(2, 16));
    add(&program, &n, sw(2, 4, 0x28));
    add(&program, &n, ori(2, 0x400));
    add(&program, &n, sw(2, 4, 0x30));
    add(&program, &n, sw(2, 4, 0x34));
    add(&program, &n, ori(2, 32));
    add(&program, &n, sw(2, 4, 0x18));
    add(&program, &n, beq(0, 0, -1));
    add(&program, &n, nop());

    const bytes = @max(0x1000 + n * 4, 0x1808);
    const image = try allocator.alloc(u8, bytes);
    @memset(image, 0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    for (program[0..n], 0..) |word, index| {
        std.mem.writeInt(u32, image[0x1000 + index * 4 ..][0..4], word, .big);
    }
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, image[0x1800 + index * 2 ..][0..2], texel, .big);
    }
    return image;
}

pub fn rspFrameImage(allocator: std.mem.Allocator) ![]u8 {
    var rsp_buf: [40]u32 = undefined;
    const rsp_len = rspFillProgram(&rsp_buf);
    var program: [256]u32 = undefined;
    var n: usize = 0;
    const add = struct {
        fn put(dst: *[256]u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.put;
    add(&program, &n, ori(1, 0xA400));
    add(&program, &n, dsll(1, 1, 16));
    add(&program, &n, daddiu(1, 1, 0x1000));
    for (rsp_buf[0..rsp_len], 0..) |word, index| {
        const hi: i32 = @intCast(word >> 16);
        const lo: i32 = @intCast(word & 0xFFFF);
        add(&program, &n, ori(2, hi));
        add(&program, &n, dsll(2, 2, 16));
        add(&program, &n, oriRs(2, 2, lo));
        add(&program, &n, sw(2, 1, @intCast(index * 4)));
    }
    add(&program, &n, ori(3, 0xA404));
    add(&program, &n, dsll(3, 3, 16));
    add(&program, &n, daddiu(3, 3, 0x10));
    add(&program, &n, ori(2, 1));
    add(&program, &n, sw(2, 3, 0));
    add(&program, &n, ori(4, 0xA440));
    add(&program, &n, dsll(4, 4, 16));
    add(&program, &n, ori(2, 2));
    add(&program, &n, sw(2, 4, 0));
    add(&program, &n, ori(2, 0x1000));
    add(&program, &n, sw(2, 4, 4));
    add(&program, &n, ori(2, 8));
    add(&program, &n, sw(2, 4, 8));
    add(&program, &n, ori(2, 16));
    add(&program, &n, sw(2, 4, 0x28));
    add(&program, &n, ori(2, 0x400));
    add(&program, &n, sw(2, 4, 0x30));
    add(&program, &n, sw(2, 4, 0x34));
    add(&program, &n, ori(2, 32));
    add(&program, &n, sw(2, 4, 0x18));
    add(&program, &n, beq(0, 0, -1));
    add(&program, &n, nop());

    const bytes = 0x1000 + n * 4;
    const image = try allocator.alloc(u8, bytes);
    @memset(image, 0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    for (program[0..n], 0..) |word, index| {
        std.mem.writeInt(u32, image[0x1000 + index * 4 ..][0..4], word, .big);
    }
    return image;
}

test "one blank presents the red and green rectangle" {
    const allocator = std.testing.allocator;
    const image = try rectangleImage(allocator);
    defer allocator.free(image);
    var first = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer first.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 8), first.width);
    try std.testing.expectEqual(@as(u32, 8), first.height);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[0].r);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[0].g);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[8].g);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[8].r);
    var second = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer second.deinit(allocator);
    try std.testing.expectEqual(first.retired, second.retired);
    try std.testing.expectEqual(first.pixels[0].r, second.pixels[0].r);
    try std.testing.expectEqual(first.pixels[8].g, second.pixels[8].g);
}

const HostBox = struct { seen: u32 = 0 };

fn hostShow(ptr: *anyopaque, pixels: []const Rgba, width: u32, height: u32) bool {
    const box: *HostBox = @ptrCast(@alignCast(ptr));
    box.seen += 1;
    std.debug.assert(width == 8 and height == 8);
    std.debug.assert(pixels[0].r == 255);
    return box.seen < 2;
}

fn hostPad(_: *anyopaque) Pad {
    return .{ .buttons = 0x8000, .x = 0, .y = 80 };
}

test "the host sees each blank and can stop the run" {
    const allocator = std.testing.allocator;
    const image = try rectangleImage(allocator);
    defer allocator.free(image);
    var box = HostBox{};
    var frame = try watch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 5, 10_000, .{
        .ptr = &box,
        .show = hostShow,
        .pad = hostPad,
    });
    defer frame.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 2), box.seen);
    try std.testing.expectEqual(@as(u8, 255), frame.pixels[0].r);
}

test "one blank presents the rsp fill rectangle" {
    const allocator = std.testing.allocator;
    const image = try rspFrameImage(allocator);
    defer allocator.free(image);
    var first = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer first.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 1127), first.retired);
    try std.testing.expectEqual(@as(u32, 8), first.width);
    try std.testing.expectEqual(@as(u32, 8), first.height);
    try std.testing.expectEqual(@as(usize, 64), first.pixels.len);
    for (first.pixels) |pixel| {
        try std.testing.expectEqual(@as(u8, 255), pixel.r);
        try std.testing.expectEqual(@as(u8, 0), pixel.g);
        try std.testing.expectEqual(@as(u8, 0), pixel.b);
        try std.testing.expectEqual(@as(u8, 0), pixel.a);
    }
    var second = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer second.deinit(allocator);
    try std.testing.expectEqual(first.retired, second.retired);
    for (first.pixels, second.pixels) |left, right| {
        try std.testing.expectEqual(left.r, right.r);
        try std.testing.expectEqual(left.g, right.g);
        try std.testing.expectEqual(left.b, right.b);
    }
}

test "one extract and one blank present the texture row" {
    const allocator = std.testing.allocator;
    const image = try rspPackImage(allocator);
    defer allocator.free(image);
    var first = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer first.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 1219), first.retired);
    try std.testing.expectEqual(@as(u32, 8), first.width);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[0].r);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[0].g);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[1].g);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[2].b);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[3].r);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[4].r);
    var second = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer second.deinit(allocator);
    try std.testing.expectEqual(first.retired, second.retired);
    try std.testing.expectEqual(first.pixels[0].r, second.pixels[0].r);
    try std.testing.expectEqual(first.pixels[1].g, second.pixels[1].g);
}

test "one blank presents the rsp texture rectangle" {
    const allocator = std.testing.allocator;
    const image = try rspTexImage(allocator);
    defer allocator.free(image);
    var first = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer first.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 1215), first.retired);
    try std.testing.expectEqual(@as(u32, 8), first.width);
    try std.testing.expectEqual(@as(u32, 8), first.height);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[0].r);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[0].g);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[1].r);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[1].g);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[2].b);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[3].r);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[3].g);
    try std.testing.expectEqual(@as(u8, 255), first.pixels[3].b);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[4].r);
    try std.testing.expectEqual(@as(u8, 0), first.pixels[8].r);
    var second = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 10_000);
    defer second.deinit(allocator);
    try std.testing.expectEqual(first.retired, second.retired);
    for (first.pixels, second.pixels) |left, right| {
        try std.testing.expectEqual(left.r, right.r);
        try std.testing.expectEqual(left.g, right.g);
        try std.testing.expectEqual(left.b, right.b);
    }
}

test "a run with no budget retires nothing" {
    const allocator = std.testing.allocator;
    const image = try rectangleImage(allocator);
    defer allocator.free(image);
    try std.testing.expectError(error.NoBudget, launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, null, null));
}

test "an unmapped load stops the run and names the pc" {
    const allocator = std.testing.allocator;
    const image = try stopImage(allocator);
    defer allocator.free(image);
    var outcome = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, 1, 100);
    defer outcome.deinit(allocator);
    try std.testing.expect(outcome.stopped);
    try std.testing.expectEqual(@as(u64, 0x80000404), outcome.pc);
    try std.testing.expect(outcome.retired < 100);
}

test "an enabled audio length does not stop the run" {
    const allocator = std.testing.allocator;
    var program: [16]u32 = undefined;
    var n: usize = 0;
    const add = struct {
        fn put(dst: *[16]u32, i: *usize, word: u32) void {
            dst[i.*] = word;
            i.* += 1;
        }
    }.put;
    add(&program, &n, ori(1, 0xA450));
    add(&program, &n, dsll(1, 1, 16));
    add(&program, &n, ori(2, 1));
    add(&program, &n, sw(2, 1, 8));
    add(&program, &n, ori(2, 32));
    add(&program, &n, sw(2, 1, 4));
    add(&program, &n, beq(0, 0, -1));
    add(&program, &n, nop());
    const image = try allocator.alloc(u8, 0x1000 + n * 4);
    defer allocator.free(image);
    @memset(image, 0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    for (program[0..n], 0..) |word, index| {
        std.mem.writeInt(u32, image[0x1000 + index * 4 ..][0..4], word, .big);
    }
    var outcome = try launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, null, 40);
    defer outcome.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 40), outcome.retired);
}
