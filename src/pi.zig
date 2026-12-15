//! PI DMA. Length registers hold the count minus one. The copy finishes before the write returns.

const cart_base: u32 = 0x10000000;

pub const Pi = struct {
    dram: u32 = 0,
    cart: u32 = 0,
    status: u32 = 0,
    latency: u32 = 0,
    pulse: u32 = 0,
    page: u32 = 0,

    pub fn read(self: *const Pi, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.dram,
            0x04 => self.cart,
            0x10 => self.status,
            0x14 => self.latency,
            0x18 => self.pulse,
            0x1C => self.page,
            else => null,
        };
    }

    pub fn write(self: *Pi, offset: u32, value: u32, rdram: []u8, cart: []const u8) bool {
        switch (offset) {
            0x00 => self.dram = value,
            0x04 => self.cart = value,
            0x08, 0x0C => self.transfer(value, offset == 0x0C, rdram, cart),
            0x10 => if (value & 2 != 0) {
                self.status &= ~@as(u32, 8);
            },
            0x14 => self.latency = value,
            0x18 => self.pulse = value,
            0x1C => self.page = value,
            else => return false,
        }
        return true;
    }

    fn transfer(self: *Pi, length_reg: u32, to_rdram: bool, rdram: []u8, cart: []const u8) void {
        self.status &= ~@as(u32, 4);
        const len: u32 = (length_reg & 0xFFFFFF) + 1;
        const dram = cpuToPhysical(self.dram);
        const cart_addr = cpuToPhysical(self.cart);
        if (dram & 7 != 0 or cart_addr & 1 != 0 or !to_rdram or cart_addr < cart_base) {
            self.status |= 4;
            return;
        }
        const off = cart_addr - cart_base;
        if (@as(u64, off) + len > cart.len or @as(u64, dram) + len > rdram.len) {
            self.status |= 4;
            return;
        }
        @memcpy(rdram[dram..][0..len], cart[off..][0..len]);
        self.status = (self.status & ~@as(u32, 1)) | 8;
    }
};

fn cpuToPhysical(addr: u32) u32 {
    if (addr >= 0x80000000) return addr & 0x1FFFFFFF;
    return addr;
}

test "a 32-byte cartridge copy matches and a misaligned dram address errors" {
    var cart: [32]u8 = undefined;
    for (&cart, 0..) |*byte, index| byte.* = @intCast(index + 1);
    var rdram = [_]u8{0} ** 0x1100;
    var pi = Pi{};
    pi.dram = 0x1000;
    pi.cart = cart_base;
    try stdExpect(pi.write(0x0C, 31, &rdram, &cart));
    try stdEqual(cart[0..32], rdram[0x1000..0x1020]);
    try stdEqualInt(8, pi.status & 0xF);

    const before = rdram[0x1004];
    pi.dram = 0x1004;
    try stdExpect(pi.write(0x0C, 31, &rdram, &cart));
    try stdEqualInt(before, rdram[0x1004]);
    try stdEqualInt(4, pi.status & 4);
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
