//! PI DMA. Length registers hold the count minus one. The copy finishes before the write returns.
//! Domain timing words store. SRAM and Flash move through the caller's save. ROM stays read-only, and a read past its end still completes.

const save_mod = @import("../cart/save.zig");

const cart_base: u32 = 0x10000000;

pub const Pi = struct {
    dram: u32 = 0,
    cart: u32 = 0,
    status: u32 = 0,
    latency: u32 = 0,
    pulse: u32 = 0,
    page: u32 = 0,
    release: u32 = 0,
    dom2_latency: u32 = 0,
    dom2_pulse: u32 = 0,
    dom2_page: u32 = 0,
    dom2_release: u32 = 0,
    /// Retired instructions left before busy clears and the interrupt is raised.
    remain: u32 = 0,

    pub const completion: u32 = 256;

    pub fn read(self: *const Pi, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.dram,
            0x04 => self.cart,
            0x10 => self.status,
            0x14 => self.latency,
            0x18 => self.pulse,
            0x1C => self.page,
            0x20 => self.release,
            0x24 => self.dom2_latency,
            0x28 => self.dom2_pulse,
            0x2C => self.dom2_page,
            0x30 => self.dom2_release,
            else => null,
        };
    }

    pub fn write(self: *Pi, offset: u32, value: u32, rdram: []u8, cart: []const u8, save: *save_mod.Save) bool {
        switch (offset) {
            0x00 => self.dram = value,
            0x04 => self.cart = value,
            0x08, 0x0C => self.transfer(value, offset == 0x0C, rdram, cart, save),
            0x10 => {
                if (value & 1 != 0) {
                    self.status &= ~@as(u32, 5);
                    self.remain = 0;
                }
                if (value & 2 != 0) self.status &= ~@as(u32, 8);
            },
            0x14 => self.latency = value,
            0x18 => self.pulse = value,
            0x1C => self.page = value,
            0x20 => self.release = value,
            0x24 => self.dom2_latency = value,
            0x28 => self.dom2_pulse = value,
            0x2C => self.dom2_page = value,
            0x30 => self.dom2_release = value,
            else => return false,
        }
        return true;
    }

    fn transfer(self: *Pi, length_reg: u32, to_rdram: bool, rdram: []u8, cart: []const u8, save: *save_mod.Save) void {
        self.status &= ~@as(u32, 4);
        const len: u32 = (length_reg & 0xFFFFFF) + 1;
        const dram = cpuToPhysical(self.dram);
        const cart_addr = cpuToPhysical(self.cart);
        if (dram & 7 != 0 or cart_addr & 1 != 0 or @as(u64, dram) + len > rdram.len) {
            self.status |= 4;
            return;
        }
        if (to_rdram and cart_addr >= cart_base) {
            const off = cart_addr - cart_base;
            const held: u32 = if (off >= cart.len) 0 else @intCast(@min(len, cart.len - off));
            if (held != 0) @memcpy(rdram[dram..][0..held], cart[off..][0..held]);
            // Past the end of the ROM the bus floats: each halfword reads as the low half of its address.
            // The copy still finishes. Paper Mario reads 0x1FFFC000 after its title screen and waits for the interrupt.
            var index = held;
            while (index < len) : (index += 1) {
                const at = cart_addr +% index;
                rdram[dram + index] = @truncate(if (at & 1 == 0) at >> 8 else at & 0xFE);
            }
            self.arm();
            return;
        }
        if (saveMove(save, cart_addr, len)) |off| {
            const n: usize = len;
            if (to_rdram and save.kind == .flash and save.mode != .read) {
                for (rdram[dram..][0..n], 0..) |*byte, index| byte.* = save_mod.flash_id[index & 7];
            } else if (to_rdram) {
                @memcpy(rdram[dram..][0..n], save.bytes[off..][0..n]);
            } else if (save.kind == .sram) {
                @memcpy(save.bytes[off..][0..n], rdram[dram..][0..n]);
            } else {
                var index: u32 = 0;
                while (index < len) : (index += 1) save.buffer[(off + index) & 127] = rdram[dram + index];
            }
            self.arm();
            return;
        }
        // Absent disk / SRAM / Flash: finish with the error bit so the game can tell the window
        // is empty, but still raise the PI interrupt. OoT softlocks after the N if the 32 KiB
        // probe at 0x08000000 never completes.
        if (cart_addr >= 0x05000000 and @as(u64, cart_addr) + len <= 0x08020000) {
            if (to_rdram) @memset(rdram[dram..][0..len], 0);
            self.status |= 4;
            self.arm();
            return;
        }
        self.status |= 4;
    }

    fn arm(self: *Pi) void {
        // Keep bit 2 (error) if the caller set it; clear IO busy leftovers other than error.
        self.status = (self.status & ~@as(u32, 0x9)) | 1;
        self.remain = completion;
    }

    pub fn retire(self: *Pi) bool {
        if (self.remain == 0) return false;
        self.remain -= 1;
        if (self.remain != 0) return false;
        self.status = (self.status & ~@as(u32, 1)) | 8;
        return true;
    }
};

fn saveMove(save: *const save_mod.Save, cart_addr: u32, len: u32) ?usize {
    if (save.kind != .sram and save.kind != .flash) return null;
    const base = save_mod.sram_base;
    if (cart_addr < base) return null;
    const off = cart_addr - base;
    if (@as(u64, off) + len > save.bytes.len) return null;
    return off;
}

fn cpuToPhysical(addr: u32) u32 {
    if (addr >= 0x80000000) return addr & 0x1FFFFFFF;
    return addr;
}

test "a 32-byte cartridge copy matches and a misaligned dram address errors" {
    var cart: [32]u8 = undefined;
    for (&cart, 0..) |*byte, index| byte.* = @intCast(index + 1);
    var rdram: [0x1100]u8 = @splat(0);
    var pi = Pi{};
    var save = save_mod.Save{};
    pi.dram = 0x1000;
    pi.cart = cart_base;
    try stdExpect(pi.write(0x0C, 31, &rdram, &cart, &save));
    try stdEqual(cart[0..32], rdram[0x1000..0x1020]);
    try stdEqualInt(1, pi.status & 0xF);
    var left: u32 = Pi.completion;
    while (left > 1) : (left -= 1) try stdExpect(!pi.retire());
    try stdExpect(pi.retire());
    try stdEqualInt(8, pi.status & 0xF);

    const before = rdram[0x1004];
    pi.dram = 0x1004;
    try stdExpect(pi.write(0x0C, 31, &rdram, &cart, &save));
    try stdEqualInt(before, rdram[0x1004]);
    try stdEqualInt(4, pi.status & 4);
}

test "a read past the end of the ROM completes with the floating bus" {
    var cart: [4]u8 = .{ 1, 2, 3, 4 };
    var rdram: [16]u8 = @splat(0x5E);
    var pi = Pi{};
    var save = save_mod.Save{};
    pi.cart = cart_base;
    try stdExpect(pi.write(0x0C, 7, &rdram, &cart, &save));
    try stdEqual(&.{ 1, 2, 3, 4, 0x00, 0x04, 0x00, 0x06 }, rdram[0..8]);

    pi.cart = 0x1FFFC000;
    try stdExpect(pi.write(0x0C, 7, &rdram, &cart, &save));
    try stdEqual(&.{ 0xC0, 0x00, 0xC0, 0x02, 0xC0, 0x04, 0xC0, 0x06 }, rdram[0..8]);
    try stdEqualInt(1, pi.status & 0xF);
    var left: u32 = Pi.completion;
    while (left > 1) : (left -= 1) try stdExpect(!pi.retire());
    try stdExpect(pi.retire());
    try stdEqualInt(8, pi.status & 0xF);
}

test "an absent save window DMA finishes with error and interrupt" {
    var cart: [4]u8 = .{ 0, 0, 0, 0 };
    var rdram: [0x9000]u8 = @splat(0x5E);
    var pi = Pi{};
    var save = save_mod.Save{};
    pi.dram = 0x1000;
    pi.cart = save_mod.sram_base;
    try stdExpect(pi.write(0x0C, 0x7FFF, &rdram, &cart, &save));
    try stdEqualInt(0, rdram[0x1000]);
    try stdEqualInt(0, rdram[0x1000 + 0x7FFF]);
    try stdEqualInt(5, pi.status & 0xF); // busy + error
    var left: u32 = Pi.completion;
    while (left > 1) : (left -= 1) try stdExpect(!pi.retire());
    try stdExpect(pi.retire());
    try stdEqualInt(0xC, pi.status & 0xF); // interrupt + error
}

fn stdExpect(ok: bool) !void {
    try @import("std").testing.expect(ok);
}
fn stdEqual(expected: []const u8, actual: []const u8) !void {
    try @import("std").testing.expectEqualSlices(u8, expected, actual);
}
fn stdEqualInt(expected: u32, actual: u32) !void {
    try @import("std").testing.expectEqual(expected, actual);
}
