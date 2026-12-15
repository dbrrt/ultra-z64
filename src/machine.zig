const std = @import("std");
const bus = @import("bus.zig");
const interpreter = @import("cpu.zig");
const pi_mod = @import("pi.zig");
const si_mod = @import("si.zig");
const vi_mod = @import("vi.zig");
const mi_mod = @import("mi.zig");
const rsp_mod = @import("rsp.zig");
const rdp_mod = @import("rdp.zig");

pub const rdram_4mib: u32 = 0x400000;
pub const rdram_8mib: u32 = 0x800000;

pub const Machine = struct {
    allocator: std.mem.Allocator,
    rdram: []u8,
    cart: []const u8,
    size: u32,
    cpu: interpreter.Cpu = .{},
    pi: pi_mod.Pi = .{},
    si: si_mod.Si = .{},
    vi: vi_mod.Vi = .{},
    mi: mi_mod.Mi = .{},
    rsp: rsp_mod.Rsp = .{},
    rdp: rdp_mod.Rdp,

    pub fn init(allocator: std.mem.Allocator, cart: []const u8, size: u32) error{ BadSize, OutOfMemory }!Machine {
        if (size != rdram_4mib and size != rdram_8mib) return error.BadSize;
        const rdram = try allocator.alloc(u8, size);
        @memset(rdram, 0);
        return .{
            .allocator = allocator,
            .rdram = rdram,
            .cart = cart,
            .size = size,
            .cpu = .{},
            .pi = .{
                .latency = if (cart.len > 3) cart[3] else 0,
                .pulse = if (cart.len > 2) cart[2] else 0,
                .page = if (cart.len > 1) cart[1] else 0,
            },
            .rdp = .{ .allocator = allocator },
        };
    }

    pub fn deinit(self: *Machine) void {
        self.rdp.deinit();
        self.allocator.free(self.rdram);
        self.rdram = &.{};
    }

    pub fn read(self: *Machine, space: bus.Space, address: u64, width: bus.Width) Access {
        const physical = switch (self.prepare(space, address, width)) {
            .physical => |value| value,
            .fault => |fault| return .{ .fault = fault },
        };
        if (self.readDevice(physical, width)) |found| return found;
        const bytes = switch (bus.locate(self.size, self.cart.len, physical, width.bytes(), false)) {
            .rdram => |offset| self.rdram[offset..][0..width.bytes()],
            .cart => |offset| self.cart[offset..][0..width.bytes()],
            .fault => |fault| return .{ .fault = fault },
        };
        return .{ .value = readInt(bytes) };
    }

    pub fn write(self: *Machine, space: bus.Space, address: u64, width: bus.Width, value: u64) ?bus.Fault {
        const physical = switch (self.prepare(space, address, width)) {
            .physical => |translated| translated,
            .fault => |fault| return fault,
        };
        switch (self.writeDevice(physical, width, value)) {
            .unclaimed => {},
            .ok => return null,
            .fault => |fault| return fault,
        }
        switch (bus.locate(self.size, self.cart.len, physical, width.bytes(), true)) {
            .rdram => |offset| {
                writeInt(self.rdram[offset..][0..width.bytes()], value);
                return null;
            },
            .cart => return .{ .kind = .read_only, .address = physical },
            .fault => |fault| return fault,
        }
    }

    fn readDevice(self: *Machine, physical: u32, width: bus.Width) ?Access {
        if (width == .word and physical >= rdp_mod.port_base and physical < rdp_mod.port_end) {
            return .{ .value = self.rdp.readReg((physical - rdp_mod.port_base) & 0x1F) };
        }
        if (width == .word and physical >= rdp_mod.span_base and physical < rdp_mod.span_base + 0x10) {
            const value = self.rdp.readSpan(physical - rdp_mod.span_base) orelse {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            };
            return .{ .value = value };
        }
        if (self.rsp.readMem(physical, width)) |value| return .{ .value = value };
        if (width == .word and physical == rsp_mod.pc_base) {
            if (!self.rsp.halted) {
                self.cpu.stopped = true;
                return .{ .fault = .{ .kind = .denied, .address = physical } };
            }
            return .{ .value = self.rsp.pc };
        }
        if (width == .word and physical >= rsp_mod.reg_base and physical < rsp_mod.reg_base + 0x20) {
            const value = self.rsp.readReg(physical - rsp_mod.reg_base) orelse {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            };
            return .{ .value = value };
        }
        if (physical >= 0x04300000 and physical < 0x04300010) {
            const value = self.mi.read(physical - 0x04300000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x04400000 and physical < 0x04400040) {
            const value = self.vi.read(physical - 0x04400000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x04600000 and physical < 0x04600020) {
            const value = self.pi.read(physical - 0x04600000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x04800000 and physical < 0x04800020) {
            const value = self.si.readReg(physical - 0x04800000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x1FC00000 and physical < 0x1FC007C0) return .{ .value = 0 };
        if (physical >= 0x1FC007C0 and @as(u64, physical) + width.bytes() <= 0x1FC00800) {
            const at = physical - 0x1FC007C0;
            return .{ .value = readInt(self.si.ram[at..][0..width.bytes()]) };
        }
        return null;
    }

    fn writeDevice(self: *Machine, physical: u32, width: bus.Width, value: u64) Claim {
        if (width == .word and physical >= rdp_mod.port_base and physical < rdp_mod.port_end) {
            self.rdp.writeReg((physical - rdp_mod.port_base) & 0x1F, @truncate(value), self.rdram, &self.rsp.dmem, &self.mi) catch {
                self.cpu.stopped = true;
                return .{ .fault = .{ .kind = .denied, .address = physical } };
            };
            self.mi.sync(&self.cpu.cop0);
            return .ok;
        }
        if (width == .word and physical >= rdp_mod.span_base and physical < rdp_mod.span_base + 0x10) {
            if (!self.rdp.writeSpan(physical - rdp_mod.span_base, @truncate(value))) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            return .ok;
        }
        if (self.rsp.writeMem(physical, width, value)) return .ok;
        if (width == .word and physical == rsp_mod.pc_base) {
            if (!self.rsp.halted) {
                self.cpu.stopped = true;
                return .{ .fault = .{ .kind = .denied, .address = physical } };
            }
            self.rsp.writePc(@truncate(value));
            return .ok;
        }
        if (width == .word and physical >= rsp_mod.reg_base and physical < rsp_mod.reg_base + 0x20) {
            switch (self.rsp.writeReg(physical - rsp_mod.reg_base, @truncate(value), self.rdram, &self.mi)) {
                .ok => {
                    self.mi.sync(&self.cpu.cop0);
                    return .ok;
                },
                .absent => return .{ .fault = .{ .kind = .unmapped, .address = physical } },
                .denied => {
                    self.rsp.stopped = true;
                    self.cpu.stopped = true;
                    return .{ .fault = .{ .kind = .denied, .address = physical } };
                },
            }
        }
        if (width != .word) {
            if (physical >= 0x1FC007C0 and @as(u64, physical) + width.bytes() <= 0x1FC00800) {
                const at = physical - 0x1FC007C0;
                writeInt(self.si.ram[at..][0..width.bytes()], value);
                if (at + width.bytes() > 63) si_mod.runJoybus(&self.si.ram, &self.si.ports);
                return .ok;
            }
            if (physical >= 0x1FC00000 and physical < 0x1FC007C0) return .{ .fault = .{ .kind = .read_only, .address = physical } };
            return .unclaimed;
        }
        if (physical >= 0x04300000 and physical < 0x04300010) {
            if (!self.mi.write(physical - 0x04300000, @truncate(value))) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            self.mi.sync(&self.cpu.cop0);
            return .ok;
        }
        if (physical >= 0x04400000 and physical < 0x04400040) {
            if (!self.vi.write(&self.mi, &self.cpu.cop0, physical - 0x04400000, @truncate(value))) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            return .ok;
        }
        if (physical >= 0x04600000 and physical < 0x04600020) {
            if (!self.pi.write(physical - 0x04600000, @truncate(value), self.rdram, self.cart)) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            self.noteFinish();
            return .ok;
        }
        if (physical >= 0x04800000 and physical < 0x04800020) {
            if (!self.si.writeReg(physical - 0x04800000, @truncate(value), self.rdram)) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            self.noteFinish();
            return .ok;
        }
        if (physical >= 0x1FC00000 and physical < 0x1FC007C0) return .{ .fault = .{ .kind = .read_only, .address = physical } };
        if (physical >= 0x1FC007C0 and physical + 4 <= 0x1FC00800) {
            const at = physical - 0x1FC007C0;
            writeInt(self.si.ram[at..][0..4], value);
            if (at + 4 > 63) si_mod.runJoybus(&self.si.ram, &self.si.ports);
            return .ok;
        }
        return .unclaimed;
    }

    fn noteFinish(self: *Machine) void {
        const si_bit: u32 = 1 << 1;
        const pi_bit: u32 = 1 << 4;
        if (self.si.status & (1 << 12) != 0) self.mi.pending |= si_bit else self.mi.pending &= ~si_bit;
        if (self.pi.status & 8 != 0) self.mi.pending |= pi_bit else self.mi.pending &= ~pi_bit;
        self.mi.sync(&self.cpu.cop0);
    }

    fn prepare(self: *const Machine, space: bus.Space, address: u64, width: bus.Width) union(enum) { physical: u32, fault: bus.Fault } {
        _ = self;
        if (!bus.aligned(address, width)) return .{ .fault = .{ .kind = .misaligned, .address = address } };
        return switch (bus.translate(space, address)) {
            .physical => |value| .{ .physical = value },
            .fault => |fault| .{ .fault = fault },
        };
    }
};

const Access = union(enum) { value: u64, fault: bus.Fault };
const Claim = union(enum) { unclaimed, ok, fault: bus.Fault };

fn readInt(bytes: []const u8) u64 {
    return switch (bytes.len) {
        1 => bytes[0],
        2 => std.mem.readInt(u16, bytes[0..2], .big),
        4 => std.mem.readInt(u32, bytes[0..4], .big),
        8 => std.mem.readInt(u64, bytes[0..8], .big),
        else => unreachable,
    };
}

fn writeInt(bytes: []u8, value: u64) void {
    switch (bytes.len) {
        1 => bytes[0] = @truncate(value),
        2 => std.mem.writeInt(u16, bytes[0..2], @truncate(value), .big),
        4 => std.mem.writeInt(u32, bytes[0..4], @truncate(value), .big),
        8 => std.mem.writeInt(u64, bytes[0..8], value, .big),
        else => unreachable,
    }
}

fn fixture() [64]u8 {
    var bytes = [_]u8{0} ** 64;
    std.mem.writeInt(u32, bytes[0..4], 0x80371240, .big);
    std.mem.writeInt(u32, bytes[4..8], 0x0000000F, .big);
    std.mem.writeInt(u32, bytes[8..12], 0x80000400, .big);
    @memcpy(bytes[0x20..0x28], "HOMEBREW");
    @memset(bytes[0x28..0x34], ' ');
    @memcpy(bytes[0x3B..0x3F], "NEDE");
    return bytes;
}

test "a size other than 4 or 8 MiB is rejected" {
    const allocator = std.testing.allocator;
    try std.testing.expectError(error.BadSize, Machine.init(allocator, &.{}, 0));
    try std.testing.expectError(error.BadSize, Machine.init(allocator, &.{}, 0x100000));
}

test "big-endian stores survive a load" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();

    try std.testing.expect(machine.write(.physical, 0, .word, 0x01020304) == null);
    switch (machine.read(.physical, 0, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x01020304), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0x02, 0x03, 0x04 }, machine.rdram[0..4]);

    try std.testing.expect(machine.write(.physical, 0, .half, 0xABCD) == null);
    switch (machine.read(.physical, 0, .half)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xABCD), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqualSlices(u8, &.{ 0xAB, 0xCD }, machine.rdram[0..2]);

    const before = machine.rdram[0];
    const misaligned = machine.write(.physical, 1, .word, 0x11223344);
    try std.testing.expect(misaligned != null and misaligned.?.kind == .misaligned);
    try std.testing.expectEqual(before, machine.rdram[0]);

    try std.testing.expect(machine.write(.physical, 0, .byte, 0x7F) == null);
    try std.testing.expectEqual(@as(u8, 0x7F), machine.rdram[0]);
    try std.testing.expectEqual(@as(u8, 0xCD), machine.rdram[1]);

    try std.testing.expect(machine.write(.physical, 0, .double, 0x0102030405060708) == null);
    try std.testing.expectEqualSlices(u8, &.{ 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 }, machine.rdram[0..8]);

    try std.testing.expect(machine.write(.virtual, 0x80000004, .word, 0xA1B2C3D4) == null);
    switch (machine.read(.physical, 4, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA1B2C3D4), value),
        .fault => return error.UnexpectedFault,
    }
}

test "8 MiB accepts the byte 4 MiB rejects" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var small = try Machine.init(allocator, &cart, rdram_4mib);
    defer small.deinit();
    var large = try Machine.init(allocator, &cart, rdram_8mib);
    defer large.deinit();

    const missed = small.write(.physical, rdram_4mib, .byte, 0x11);
    try std.testing.expect(missed != null and missed.?.kind == .unmapped);
    try std.testing.expectEqual(@as(u64, rdram_4mib), missed.?.address);

    try std.testing.expect(large.write(.physical, rdram_4mib, .byte, 0x11) == null);
    switch (large.read(.physical, rdram_4mib, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x11), value),
        .fault => return error.UnexpectedFault,
    }
}

test "the cartridge window is readable from kseg1 and rejects stores" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();

    switch (machine.read(.physical, bus.cart_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x80371240), value),
        .fault => return error.UnexpectedFault,
    }
    switch (machine.read(.virtual, 0xB0000000, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x80371240), value),
        .fault => return error.UnexpectedFault,
    }

    const fault = machine.write(.physical, bus.cart_base, .word, 0);
    try std.testing.expect(fault != null and fault.?.kind == .read_only);
    switch (machine.read(.physical, bus.cart_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x80371240), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqual(@as(u8, 0x80), cart[0]);
}

test "an unknown address is named and writes nothing" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();

    switch (machine.read(.physical, bus.unmapped_pin, .word)) {
        .value => return error.UnexpectedValue,
        .fault => |fault| {
            try std.testing.expectEqual(bus.Fault.Kind.unmapped, fault.kind);
            try std.testing.expectEqual(@as(u64, bus.unmapped_pin), fault.address);
        },
    }
    const fault = machine.write(.physical, bus.unmapped_pin, .byte, 0xFF);
    try std.testing.expect(fault != null and fault.?.address == bus.unmapped_pin);
    try std.testing.expectEqual(@as(u8, 0), machine.rdram[0]);

    switch (machine.read(.virtual, 0, .byte)) {
        .value => return error.UnexpectedValue,
        .fault => |miss| try std.testing.expectEqual(bus.Fault.Kind.unmapped, miss.kind),
    }
}

test "clearing a finish bit clears that interrupt" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    try std.testing.expect(machine.write(.physical, 0x0430000C, .word, 1 << 9) == null);
    try std.testing.expect(machine.write(.physical, 0x04600000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x04600004, .word, 0x10000000) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 31) == null);
    try std.testing.expect(machine.mi.pending & (1 << 4) != 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) != 0);
    try std.testing.expect(machine.write(.physical, 0x04600010, .word, 2) == null);
    try std.testing.expect(machine.pi.status & 8 == 0);
    try std.testing.expect(machine.mi.pending & (1 << 4) == 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) == 0);

    try std.testing.expect(machine.write(.physical, 0x0430000C, .word, 1 << 3) == null);
    try std.testing.expect(machine.write(.physical, 0x04800000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x04800004, .word, 0) == null);
    try std.testing.expect(machine.mi.pending & (1 << 1) != 0);
    try std.testing.expect(machine.write(.physical, 0x04800018, .word, 1 << 12) == null);
    try std.testing.expect(machine.si.status & (1 << 12) == 0);
    try std.testing.expect(machine.mi.pending & (1 << 1) == 0);
}
