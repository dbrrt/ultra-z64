const std = @import("std");
const bus = @import("../bus/bus.zig");
const interpreter = @import("../cpu/cpu.zig");
const ai_mod = @import("../audio/ai.zig");
const save_mod = @import("../cart/save.zig");
const pi_mod = @import("../bus/pi.zig");
const si_mod = @import("../bus/si.zig");
const vi_mod = @import("../video/vi.zig");
const mi_mod = @import("../bus/mi.zig");
const rsp_mod = @import("../rsp/rsp.zig");
const rdp_mod = @import("../rdp/rdp.zig");

pub const rdram_4mib: u32 = 0x400000;
pub const rdram_8mib: u32 = 0x800000;

pub const Machine = struct {
    allocator: std.mem.Allocator,
    rdram: []u8,
    cart: []const u8,
    size: u32,
    cpu: interpreter.Cpu = .{},
    ai: ai_mod.Ai = .{},
    pi: pi_mod.Pi = .{},
    si: si_mod.Si = .{},
    vi: vi_mod.Vi = .{},
    mi: mi_mod.Mi = .{},
    rsp: rsp_mod.Rsp = .{},
    rdp: rdp_mod.Rdp,
    save: save_mod.Save = .{},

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

    pub fn attachSave(self: *Machine, kind: u8, bytes: []u8) error{ UnknownKind, BadLength }!void {
        const selected: u8 = if (kind == 0) save_mod.headerByte(self.cart) else kind;
        var resolved = try save_mod.resolve(selected);
        // Kind 1 is EEPROM. 512 bytes is 4 Kbit; 2048 bytes is 16 Kbit.
        if (resolved == .eeprom and bytes.len == save_mod.eeprom16_len) resolved = .eeprom16;
        if (bytes.len != save_mod.sizeOf(resolved)) return error.BadLength;
        self.save = .{ .kind = resolved, .bytes = bytes };
    }

    pub fn read(self: *Machine, space: bus.Space, address: u64, width: bus.Width) Access {
        const physical = switch (self.prepare(space, address, width)) {
            .physical => |value| value,
            .fault => |fault| return .{ .fault = fault },
        };
        const nbytes = width.bytes();
        // Instruction fetch and most loads land in RDRAM. Skip the device walk for that range.
        if (@as(u64, physical) + nbytes <= self.size) {
            return .{ .value = readInt(self.rdram[physical..][0..nbytes]) };
        }
        if (self.readDevice(physical, width)) |found| return found;
        const bytes = switch (bus.locate(self.size, self.cart.len, physical, nbytes, false)) {
            .rdram => |offset| self.rdram[offset..][0..nbytes],
            .cart => |offset| self.cart[offset..][0..nbytes],
            .fault => |fault| return .{ .fault = fault },
        };
        return .{ .value = readInt(bytes) };
    }

    pub fn write(self: *Machine, space: bus.Space, address: u64, width: bus.Width, value: u64) ?bus.Fault {
        const physical = switch (self.prepare(space, address, width)) {
            .physical => |translated| translated,
            .fault => |fault| return fault,
        };
        const nbytes = width.bytes();
        if (@as(u64, physical) + nbytes <= self.size) {
            writeInt(self.rdram[physical..][0..nbytes], value);
            return null;
        }
        switch (self.writeDevice(physical, width, value)) {
            .unclaimed => {},
            .ok => return null,
            .fault => |fault| return fault,
        }
        switch (bus.locate(self.size, self.cart.len, physical, nbytes, true)) {
            .rdram => |offset| {
                writeInt(self.rdram[offset..][0..nbytes], value);
                return null;
            },
            // CPU stores into the cartridge window leave ROM alone and do not stop the run.
            // PI DMA into ROM is refused separately (wave 057).
            .cart => return null,
            .fault => |fault| {
                if (physical >= bus.cart_base and physical < 0x1FC00000) return null;
                return fault;
            },
        }
    }

    fn readDevice(self: *Machine, physical: u32, width: bus.Width) ?Access {
        switch (self.save.load(physical, width.bytes())) {
            .miss => {},
            .value => |value| return .{ .value = value },
            .unmapped => return .{ .fault = .{ .kind = .unmapped, .address = physical } },
        }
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
        if (width == .word and physical >= 0x04500000 and physical < 0x04500018) {
            const value = self.ai.read(physical - 0x04500000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x04600000 and physical < 0x04600034) {
            const value = self.pi.read(physical - 0x04600000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        if (physical >= 0x04800000 and physical < 0x04800020) {
            const value = self.si.readReg(physical - 0x04800000) orelse return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            return .{ .value = value };
        }
        // No disk drive or cart-domain device is attached. Mario Kart reads 0xA5000508; OoT probes 0xA6000000.
        // Through 0x08020000 covers an absent SRAM/Flash window (and Flash command word).
        if (physical >= 0x05000000 and @as(u64, physical) + width.bytes() <= 0x08020000) return .{ .value = 0 };
        if (physical >= 0x1FC00000 and physical < 0x1FC007C0) return .{ .value = 0 };
        if (physical >= 0x1FC007C0 and @as(u64, physical) + width.bytes() <= 0x1FC00800) {
            const at = physical - 0x1FC007C0;
            return .{ .value = readInt(self.si.ram[at..][0..width.bytes()]) };
        }
        return null;
    }

    fn writeDevice(self: *Machine, physical: u32, width: bus.Width, value: u64) Claim {
        switch (self.save.store(physical, width.bytes(), value)) {
            .miss => {},
            .ok => return .ok,
            .unmapped => return .{ .fault = .{ .kind = .unmapped, .address = physical } },
        }
        // Absent disk / SRAM / Flash: open bus through the Flash command word.
        if (physical >= 0x05000000 and @as(u64, physical) + width.bytes() <= 0x08020000) return .ok;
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
                if (at + width.bytes() > 63) si_mod.runJoybus(&self.si.ram, &self.si.ports, &self.save);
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
        if (physical >= 0x04500000 and physical < 0x04500018) {
            self.ai.pace = vi_mod.Vi.instructionsPerSecond(self.vi.vsync);
            switch (self.ai.write(physical - 0x04500000, @truncate(value), self.rdram)) {
                .ok => {
                    self.noteFinish();
                    return .ok;
                },
                .absent => return .{ .fault = .{ .kind = .unmapped, .address = physical } },
                .denied => {
                    self.cpu.stopped = true;
                    return .{ .fault = .{ .kind = .denied, .address = physical } };
                },
            }
        }
        if (physical >= 0x04600000 and physical < 0x04600034) {
            if (!self.pi.write(physical - 0x04600000, @truncate(value), self.rdram, self.cart, &self.save)) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            self.noteFinish();
            return .ok;
        }
        if (physical >= 0x04800000 and physical < 0x04800020) {
            if (!self.si.writeReg(physical - 0x04800000, @truncate(value), self.rdram, &self.save)) {
                return .{ .fault = .{ .kind = .unmapped, .address = physical } };
            }
            self.noteFinish();
            return .ok;
        }
        if (physical >= 0x1FC00000 and physical < 0x1FC007C0) return .{ .fault = .{ .kind = .read_only, .address = physical } };
        if (physical >= 0x1FC007C0 and physical + 4 <= 0x1FC00800) {
            const at = physical - 0x1FC007C0;
            writeInt(self.si.ram[at..][0..4], value);
            if (at + 4 > 63) si_mod.runJoybus(&self.si.ram, &self.si.ports, &self.save);
            return .ok;
        }
        return .unclaimed;
    }

    /// One retired instruction on the cartridge and audio timers.
    pub fn retireTimers(self: *Machine) void {
        const copied = self.pi.retire();
        const started = self.ai.retire();
        if (copied or started) self.noteFinish();
    }

    /// Instructions that can retire before a timer fires. The next one may raise an interrupt.
    pub fn quietTimers(self: *const Machine) u32 {
        const none = std.math.maxInt(u32);
        const copy = if (self.pi.remain == 0) none else self.pi.remain - 1;
        const audio = if (self.ai.remain == 0) none else self.ai.remain - 1;
        return @min(copy, audio);
    }

    /// The same as `retireTimers` that many times. The caller keeps the count within `quietTimers`.
    pub fn retireQuiet(self: *Machine, retires: u32) void {
        self.pi.remain -|= retires;
        self.ai.remain -|= retires;
    }

    fn noteFinish(self: *Machine) void {
        const si_bit: u32 = 1 << 1;
        const ai_bit: u32 = 1 << 2;
        const pi_bit: u32 = 1 << 4;
        if (self.si.status & (1 << 12) != 0) self.mi.pending |= si_bit else self.mi.pending &= ~si_bit;
        if (self.ai.interrupt) self.mi.pending |= ai_bit else self.mi.pending &= ~ai_bit;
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
    var bytes: [64]u8 = @splat(0);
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

test "the cartridge window is readable from kseg1 and ignores stores" {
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

    try std.testing.expect(machine.write(.physical, bus.cart_base, .word, 0) == null);
    switch (machine.read(.physical, bus.cart_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x80371240), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqual(@as(u8, 0x80), cart[0]);
    // Past the image, still inside the cart window: ignore, do not fault.
    try std.testing.expect(machine.write(.physical, bus.cart_base + @as(u32, @intCast(cart.len)) + 0x10, .word, 0xA5) == null);
}

test "an absent disk drive reads as zero" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    switch (machine.read(.virtual, 0xA5000508, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expect(machine.write(.virtual, 0xA5000508, .word, 0xFF) == null);
    switch (machine.read(.physical, bus.unmapped_pin, .word)) {
        .fault => |fault| try std.testing.expectEqual(bus.Fault.Kind.unmapped, fault.kind),
        .value => return error.UnexpectedValue,
    }
}

test "an absent cart domain reads as zero" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    machine.rdram[0] = 0x5E;
    switch (machine.read(.virtual, 0xA6000000, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expect(machine.write(.virtual, 0xA6000000, .word, 0xFF) == null);
    try std.testing.expectEqual(@as(u8, 0x5E), machine.rdram[0]);
    try std.testing.expect(!machine.cpu.stopped);
    switch (machine.read(.physical, bus.unmapped_pin, .word)) {
        .fault => |fault| try std.testing.expectEqual(bus.Fault.Kind.unmapped, fault.kind),
        .value => return error.UnexpectedValue,
    }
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

test "the video interrupt stays until the line register is written" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    try std.testing.expect(machine.write(.physical, 0x0430000C, .word, 1 << 7) == null);
    try std.testing.expect(machine.write(.physical, 0x0440000C, .word, 2) == null);
    machine.vi.line = 2;
    machine.vi.publish(&machine.mi, &machine.cpu.cop0);
    try std.testing.expect(machine.mi.pending & mi_mod.Mi.vi_bit != 0);
    machine.vi.line = 3;
    machine.vi.publish(&machine.mi, &machine.cpu.cop0);
    try std.testing.expect(machine.mi.pending & mi_mod.Mi.vi_bit != 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) != 0);
    switch (machine.read(.physical, 0x04300008, .word)) {
        .value => |pending| try std.testing.expect(pending & mi_mod.Mi.vi_bit != 0),
        .fault => return error.UnexpectedValue,
    }
    switch (machine.read(.physical, 0x04400010, .word)) {
        .value => |line| try std.testing.expectEqual(@as(u64, 3), line),
        .fault => return error.UnexpectedValue,
    }
    try std.testing.expect(machine.write(.physical, 0x04400010, .word, 0) == null);
    try std.testing.expectEqual(@as(u32, 3), machine.vi.line);
    switch (machine.read(.physical, 0x04400010, .word)) {
        .value => |line| try std.testing.expectEqual(@as(u64, 3), line),
        .fault => return error.UnexpectedValue,
    }
    try std.testing.expect(machine.mi.pending & mi_mod.Mi.vi_bit == 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) == 0);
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
    try std.testing.expect(machine.pi.status & 1 != 0);
    try std.testing.expect(machine.mi.pending & (1 << 4) == 0);
    finishPi(&machine);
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

    try std.testing.expect(machine.write(.physical, 0x04800004, .word, 0) == null);
    try std.testing.expect(machine.mi.pending & (1 << 1) != 0);
    try std.testing.expect(machine.write(.physical, 0x04800018, .word, 0) == null);
    try std.testing.expect(machine.si.status & (1 << 12) == 0);
    try std.testing.expect(machine.mi.pending & (1 << 1) == 0);
}

test "an audio length write returns the samples and sets the interrupt" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    var samples: [128]u8 = @splat(0xFF);
    machine.ai.samples = &samples;
    for (0..128) |index| machine.rdram[index] = @intCast(index);

    try std.testing.expect(machine.write(.physical, 0x0430000C, .word, 1 << 5) == null);
    try std.testing.expect(machine.write(.physical, 0x04500000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x04500010, .word, 1103) == null);
    try std.testing.expect(machine.write(.physical, 0x04500014, .word, 15) == null);
    try std.testing.expect(machine.write(.physical, 0x04500008, .word, 1) == null);
    try std.testing.expect(machine.write(.physical, 0x04500004, .word, 128) == null);

    try std.testing.expectEqualSlices(u8, machine.rdram[0..128], &samples);
    try std.testing.expectEqual(@as(usize, 128), machine.ai.used);
    try std.testing.expectEqual(@as(u32, 1103), machine.ai.period);
    try std.testing.expectEqual(@as(u32, 15), machine.ai.bit_period);
    try std.testing.expectEqual(@as(u64, 0), machine.cpu.cop0.count);
    switch (machine.read(.physical, 0x04500004, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.UnexpectedFault,
    }
    switch (machine.read(.physical, 0x04500010, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0), value),
        .fault => return error.UnexpectedFault,
    }
    switch (machine.read(.physical, 0x0450000C, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x03100000), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expect(machine.mi.pending & (1 << 2) != 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) != 0);

    try std.testing.expect(machine.write(.physical, 0x0450000C, .word, 0) == null);
    try std.testing.expect(machine.mi.pending & (1 << 2) == 0);
    try std.testing.expect(machine.cpu.cop0.cause & (1 << 10) == 0);
    try std.testing.expectEqualSlices(u8, machine.rdram[0..128], &samples);

    const past = machine.write(.physical, 0x04500000, .word, 0x3FFF00);
    try std.testing.expect(past == null);
    const stopped = machine.write(.physical, 0x04500004, .word, 0x200);
    try std.testing.expect(stopped != null and stopped.?.kind == .denied);
    try std.testing.expect(machine.cpu.stopped);
    try std.testing.expectEqual(@as(usize, 128), machine.ai.used);
    try std.testing.expectEqualSlices(u8, machine.rdram[0..128], &samples);
    try std.testing.expect(machine.mi.pending & (1 << 2) == 0);
}

test "one byte of each save kind reads back and an unknown kind changes nothing" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    // Absent save: SRAM/Flash window is open bus (ignore), same as 0x05000000–0x07FFFFFF.
    try std.testing.expect(machine.write(.physical, save_mod.sram_base, .byte, 0xA5) == null);
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xE1000000) == null);

    var junk: [4]u8 = @splat(0x11);
    try std.testing.expectError(error.UnknownKind, machine.attachSave(4, &junk));
    try std.testing.expectEqual(@as(u8, 0x11), junk[0]);
    try std.testing.expectError(error.BadLength, machine.attachSave(2, &junk));
    try std.testing.expectEqual(@as(u8, 0x11), junk[0]);
    try std.testing.expect(machine.write(.physical, save_mod.sram_base, .byte, 0xA5) == null);

    var eeprom: [save_mod.eeprom_len]u8 = @splat(0x11);
    try machine.attachSave(1, &eeprom);
    // EEPROM sits on joybus channel 4 after four empty controller slots.
    const write_frame = [_]u8{ 0, 0, 0, 0, 10, 1, 0x05, 0, 0xA5, 0, 0, 0, 0, 0, 0, 0, 0, 0xFE };
    for (write_frame, 0..) |byte, index| {
        try std.testing.expect(machine.write(.physical, 0x1FC007C0 + index, .byte, byte) == null);
    }
    try std.testing.expect(machine.write(.physical, 0x1FC007FF, .byte, 1) == null);
    try std.testing.expectEqual(@as(u8, 0xA5), eeprom[0]);
    try std.testing.expectEqual(@as(u8, 0), eeprom[1]);
    try std.testing.expectEqual(@as(u8, 0x11), eeprom[8]);
    try std.testing.expectEqual(@as(u8, 0), machine.si.ram[63]);
    const read_frame = [_]u8{ 0, 0, 0, 0, 2, 8, 0x04, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFE };
    for (read_frame, 0..) |byte, index| {
        try std.testing.expect(machine.write(.physical, 0x1FC007C0 + index, .byte, byte) == null);
    }
    try std.testing.expect(machine.write(.physical, 0x1FC007FF, .byte, 1) == null);
    try std.testing.expectEqual(@as(u8, 0xA5), machine.si.ram[8]);
    try std.testing.expectEqual(@as(u64, 0), machine.cpu.cop0.count);

    const sram = try allocator.alloc(u8, save_mod.sram_len);
    defer allocator.free(sram);
    @memset(sram, 0x11);
    try machine.attachSave(2, sram);
    try std.testing.expect(machine.write(.physical, save_mod.sram_base, .byte, 0xA5) == null);
    switch (machine.read(.physical, save_mod.sram_base, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA5), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqual(@as(u8, 0x11), sram[1]);
    var again = try Machine.init(allocator, &cart, rdram_4mib);
    defer again.deinit();
    try again.attachSave(2, sram);
    switch (again.read(.physical, save_mod.sram_base, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA5), value),
        .fault => return error.UnexpectedFault,
    }

    var header = fixture();
    header[save_mod.header_at] = 2;
    var named = try Machine.init(allocator, &header, rdram_4mib);
    defer named.deinit();
    @memset(sram, 0);
    try named.attachSave(0, sram);
    try std.testing.expect(named.write(.physical, save_mod.sram_base, .byte, 0xA5) == null);
    switch (named.read(.physical, save_mod.sram_base, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA5), value),
        .fault => return error.UnexpectedFault,
    }

    const flash = try allocator.alloc(u8, save_mod.flash_len);
    defer allocator.free(flash);
    @memset(flash, 0x11);
    try machine.attachSave(3, flash);
    try std.testing.expect(machine.write(.physical, save_mod.flash_base, .byte, 0xA5) == null);
    try std.testing.expectEqual(@as(u8, 0x11), flash[0]);
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xB4000000) == null);
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xA5000000) == null);
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xF0000000) == null);
    switch (machine.read(.physical, save_mod.flash_base, .byte)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xA5), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqual(@as(u8, 0), flash[1]);
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xE1000000) == null);
    switch (machine.read(.physical, save_mod.flash_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x11118004), value),
        .fault => return error.UnexpectedFault,
    }
    try std.testing.expectEqual(@as(u8, 0xA5), flash[0]);
}

fn finishPi(machine: *Machine) void {
    var left: u32 = pi_mod.Pi.completion;
    while (left > 0) : (left -= 1) machine.retireTimers();
}

fn readWord(machine: *Machine, addr: u32) !u64 {
    return switch (machine.read(.physical, addr, .word)) {
        .value => |value| value,
        .fault => error.UnexpectedFault,
    };
}

test "domain timing words read back and the next word stays unmapped" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    try std.testing.expect(machine.write(.physical, 0x04600014, .word, 0x40) == null);
    try std.testing.expect(machine.write(.physical, 0x04600020, .word, 0x12) == null);
    try std.testing.expectEqual(@as(u64, 0x40), try readWord(&machine, 0x04600014));
    try std.testing.expectEqual(@as(u64, 0x12), try readWord(&machine, 0x04600020));
    try std.testing.expect(machine.write(.physical, 0x04600024, .word, 1) == null);
    try std.testing.expect(machine.write(.physical, 0x04600028, .word, 2) == null);
    try std.testing.expect(machine.write(.physical, 0x0460002C, .word, 3) == null);
    try std.testing.expect(machine.write(.physical, 0x04600030, .word, 4) == null);
    try std.testing.expectEqual(@as(u64, 1), try readWord(&machine, 0x04600024));
    try std.testing.expectEqual(@as(u64, 2), try readWord(&machine, 0x04600028));
    try std.testing.expectEqual(@as(u64, 3), try readWord(&machine, 0x0460002C));
    try std.testing.expectEqual(@as(u64, 4), try readWord(&machine, 0x04600030));
    try std.testing.expectEqual(@as(u64, 0x12), try readWord(&machine, 0x04600020));
    const past = machine.read(.physical, 0x04600034, .word);
    try std.testing.expect(past == .fault and past.fault.kind == .unmapped);
    const unknown = machine.read(.physical, 0x04900000, .word);
    try std.testing.expect(unknown == .fault and unknown.fault.kind == .unmapped);
}

test "a reset write clears the error bit and leaves the interrupt" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    machine.rdram[0] = 0x5E;
    try std.testing.expect(machine.write(.physical, 0x04600000, .word, 4) == null);
    try std.testing.expect(machine.write(.physical, 0x04600004, .word, 0x10000000) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 7) == null);
    try std.testing.expect(machine.pi.status & 4 != 0);
    try std.testing.expectEqual(@as(u8, 0x5E), machine.rdram[0]);
    try std.testing.expect(machine.write(.physical, 0x04600010, .word, 1) == null);
    try std.testing.expect(machine.pi.status & 4 == 0);
    try std.testing.expect(machine.pi.status & 8 == 0);

    try std.testing.expect(machine.write(.physical, 0x04600000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 7) == null);
    try std.testing.expect(machine.pi.status & 1 != 0);
    try std.testing.expect(machine.pi.status & 8 == 0);
    finishPi(&machine);
    try std.testing.expect(machine.pi.status & 8 != 0);
    try std.testing.expect(machine.write(.physical, 0x04600010, .word, 1) == null);
    try std.testing.expect(machine.pi.status & 8 != 0);
    try std.testing.expect(machine.write(.physical, 0x04600010, .word, 2) == null);
    try std.testing.expect(machine.pi.status & 8 == 0);
}

test "sram moves both ways and a rom write copies nothing" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    const sram = try allocator.alloc(u8, save_mod.sram_len);
    defer allocator.free(sram);
    @memset(sram, 0);
    for (0..8) |index| sram[index] = @intCast(index + 1);
    try machine.attachSave(2, sram);
    try std.testing.expect(machine.write(.physical, 0x04600000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x04600004, .word, save_mod.sram_base) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 7) == null);
    try std.testing.expectEqualSlices(u8, sram[0..8], machine.rdram[0..8]);
    try std.testing.expect(machine.mi.pending & (1 << 4) == 0);
    finishPi(&machine);
    try std.testing.expect(machine.mi.pending & (1 << 4) != 0);

    for (0..8) |index| machine.rdram[index] = @intCast(index + 9);
    try std.testing.expect(machine.write(.physical, 0x04600008, .word, 7) == null);
    try std.testing.expectEqualSlices(u8, machine.rdram[0..8], sram[0..8]);

    var rom = try Machine.init(allocator, &cart, rdram_4mib);
    defer rom.deinit();
    const kept = cart[0];
    rom.rdram[0] = 0x5E;
    try std.testing.expect(rom.write(.physical, 0x04600000, .word, 0) == null);
    try std.testing.expect(rom.write(.physical, 0x04600004, .word, 0x10000000) == null);
    try std.testing.expect(rom.write(.physical, 0x04600008, .word, 7) == null);
    try std.testing.expect(rom.pi.status & 4 != 0);
    try std.testing.expect(rom.pi.status & 8 == 0);
    try std.testing.expectEqual(@as(u8, 0x5E), rom.rdram[0]);
    try std.testing.expectEqual(kept, cart[0]);
}

test "the version word reads back and a write leaves it" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    try std.testing.expectEqual(@as(u64, mi_mod.Mi.version), try readWord(&machine, 0x04300004));
    try std.testing.expect(machine.write(.physical, 0x04300004, .word, 0xFFFFFFFF) == null);
    try std.testing.expectEqual(@as(u64, mi_mod.Mi.version), try readWord(&machine, 0x04300004));
    try std.testing.expectEqual(@as(u32, 0), machine.mi.pending);
}

test "flash dma reads bytes and a write fills the buffer" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();
    const flash = try allocator.alloc(u8, save_mod.flash_len);
    defer allocator.free(flash);
    @memset(flash, 0x11);
    for (0..8) |index| flash[index] = @intCast(index + 1);
    try machine.attachSave(3, flash);
    try std.testing.expect(machine.write(.physical, 0x04600000, .word, 0) == null);
    try std.testing.expect(machine.write(.physical, 0x04600004, .word, save_mod.flash_base) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 7) == null);
    try std.testing.expectEqualSlices(u8, flash[0..8], machine.rdram[0..8]);

    for (0..8) |index| machine.rdram[index] = 0xA5;
    try std.testing.expect(machine.write(.physical, 0x04600008, .word, 7) == null);
    try std.testing.expectEqual(@as(u8, 0xA5), machine.save.buffer[0]);
    try std.testing.expectEqual(@as(u8, 0xA5), machine.save.buffer[7]);
    try std.testing.expectEqual(@as(u8, 1), flash[0]);

    // In status mode a DMA reads the chip, not the save.
    try std.testing.expect(machine.write(.physical, save_mod.flash_cmd, .word, 0xE1000000) == null);
    try std.testing.expect(machine.write(.physical, 0x0460000C, .word, 7) == null);
    try std.testing.expectEqualSlices(u8, &save_mod.flash_id, machine.rdram[0..8]);
}

fn siDma(machine: *Machine, dram: u32, into_pif: bool) !void {
    try std.testing.expect(machine.write(.physical, 0x04800000, .word, dram) == null);
    const reg: u32 = if (into_pif) 0x04800010 else 0x04800004;
    try std.testing.expect(machine.write(.physical, reg, .word, 0) == null);
}

test "an SI read runs a Controller Pak frame whose execute bit is already clear" {
    const allocator = std.testing.allocator;
    const cart = fixture();
    var machine = try Machine.init(allocator, &cart, rdram_4mib);
    defer machine.deinit();

    const info = [_]u8{ 0xFF, 0x01, 0x03, 0x00, 0xFF, 0xFF, 0xFF, 0xFE };
    @memset(machine.rdram[0..64], 0);
    @memcpy(machine.rdram[0..info.len], &info);
    machine.rdram[63] = 1;
    try siDma(&machine, 0, true);
    try siDma(&machine, 0, false);
    try std.testing.expectEqual(@as(u8, 0x01), machine.rdram[6]);

    const id_addr: u16 = 0x20 | 0x15;
    @memset(machine.rdram[0..64], 0);
    machine.rdram[0] = 0xFF;
    machine.rdram[1] = 3;
    machine.rdram[2] = 33;
    machine.rdram[3] = 0x02;
    machine.rdram[4] = @truncate(id_addr >> 8);
    machine.rdram[5] = @truncate(id_addr);
    machine.rdram[39] = 0xFE;
    machine.rdram[63] = 1;
    try siDma(&machine, 0, true);
    try siDma(&machine, 0, false);
    try std.testing.expectEqual(@as(u8, 0x55), machine.rdram[6]);

    const fat_addr: u16 = 0x100 | 0x16;
    machine.rdram[4] = @truncate(fat_addr >> 8);
    machine.rdram[5] = @truncate(fat_addr);
    machine.rdram[63] = 0;
    try siDma(&machine, 0, true);
    try siDma(&machine, 0, false);
    try std.testing.expectEqual(@as(u8, 0x00), machine.rdram[6]);
    try std.testing.expectEqual(@as(u8, 0x71), machine.rdram[7]);
}
