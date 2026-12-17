const std = @import("std");

pub const cart_base: u32 = 0x10000000;
pub const unmapped_pin: u32 = 0x04900000;

pub const Width = enum(u8) {
    byte = 1,
    half = 2,
    word = 4,
    double = 8,

    pub fn bytes(self: Width) u32 {
        return @intFromEnum(self);
    }
};

pub const Space = enum { virtual, physical };

pub const Fault = struct {
    kind: Kind,
    address: u64,

    pub const Kind = enum { misaligned, read_only, unmapped, denied };
};

pub const Located = union(enum) {
    rdram: u32,
    cart: u32,
    fault: Fault,
};

pub fn translate(space: Space, address: u64) union(enum) { physical: u32, fault: Fault } {
    switch (space) {
        .physical => {
            if (address > 0xFFFFFFFF) return .{ .fault = .{ .kind = .unmapped, .address = address } };
            return .{ .physical = @intCast(address) };
        },
        .virtual => {
            if (address >= 0x80000000 and address <= 0x9FFFFFFF) {
                return .{ .physical = @intCast(address & 0x1FFFFFFF) };
            }
            if (address >= 0xA0000000 and address <= 0xBFFFFFFF) {
                return .{ .physical = @intCast(address & 0x1FFFFFFF) };
            }
            return .{ .fault = .{ .kind = .unmapped, .address = address } };
        },
    }
}

pub fn locate(rdram_size: u32, cart_len: usize, physical: u32, width: u32, writing: bool) Located {
    const end = @as(u64, physical) + width;
    if (end <= rdram_size) return .{ .rdram = physical };
    const cart_end = @as(u64, cart_base) + cart_len;
    if (physical >= cart_base and end <= cart_end) {
        if (writing) return .{ .fault = .{ .kind = .read_only, .address = physical } };
        return .{ .cart = physical - cart_base };
    }
    return .{ .fault = .{ .kind = .unmapped, .address = physical } };
}

pub fn aligned(address: u64, width: Width) bool {
    const mask: u64 = width.bytes() - 1;
    return address & mask == 0;
}

test "kseg0 and kseg1 drop the top three bits" {
    const kseg0 = translate(.virtual, 0x80000000);
    try std.testing.expectEqual(@as(u32, 0), kseg0.physical);
    const kseg1 = translate(.virtual, 0xA0000000);
    try std.testing.expectEqual(@as(u32, 0), kseg1.physical);
    const window = translate(.virtual, 0xB0000000);
    try std.testing.expectEqual(cart_base, window.physical);
    const user = translate(.virtual, 0);
    try std.testing.expectEqual(Fault.Kind.unmapped, user.fault.kind);
}
