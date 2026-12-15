//! Boot a cartridge and run until a vertical blank or the instruction budget.

const std = @import("std");
const boot_mod = @import("boot.zig");
const machine_mod = @import("machine.zig");
const vi_mod = @import("vi.zig");

pub const Rgba = vi_mod.Rgba;

pub const Outcome = struct {
    pixels: []Rgba,
    width: u32,
    height: u32,
    retired: u32,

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
    if (blanks == null and instructions == null) return error.NoBudget;
    var machine = try machine_mod.Machine.init(allocator, image, memory);
    defer machine.deinit();
    try boot_mod.boot(&machine, image, identity, video);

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
        const before = machine.cpu.cop0.count;
        machine.cpu.run(&machine, 1);
        if (machine.cpu.cop0.count == before) continue;
        retired += 1;
        into_line += 1;
        if (into_line < 32 or machine.vi.vsync == 0) continue;
        into_line = 0;
        machine.vi.line += 1;
        if (machine.vi.vsync != 0 and machine.vi.line >= machine.vi.vsync) {
            machine.vi.line = 0;
            seen += 1;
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
            }
        }
        machine.vi.publish(&machine.mi, &machine.cpu.cop0);
    }
    return .{ .pixels = pixels, .width = width, .height = height, .retired = retired };
}

pub fn rectangleImage(allocator: std.mem.Allocator) ![]u8 {
    var program: [80]u32 = undefined;
    const len = emitRectangle(&program);
    const bytes = (0x1000 + len * 4);
    const image = try allocator.alloc(u8, bytes);
    @memset(image, 0);
    std.mem.writeInt(u32, image[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, image[8..12], 0x80000400, .big);
    for (program[0..len], 0..) |word, index| {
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

test "a run with no budget retires nothing" {
    const allocator = std.testing.allocator;
    const image = try rectangleImage(allocator);
    defer allocator.free(image);
    try std.testing.expectError(error.NoBudget, launch(allocator, image, 0, .ntsc, machine_mod.rdram_4mib, null, null));
}
