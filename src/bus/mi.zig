//! MIPS interface interrupt bits. A masked pending bit raises Cause bit 10.

const cop0_mod = @import("../cpu/cop0.zig");

pub const Mi = struct {
    mode: u32 = 0,
    mask: u32 = 0,
    pending: u32 = 0,

    pub const version: u32 = 0x02020102;
    pub const sp_bit: u32 = 1 << 0;
    pub const vi_bit: u32 = 1 << 3;
    pub const dp_bit: u32 = 1 << 5;
    pub const cause_line: u64 = 1 << 10;

    pub fn read(self: *const Mi, offset: u32) ?u32 {
        return switch (offset) {
            0x00 => self.mode,
            0x04 => version,
            0x08 => self.pending,
            0x0C => self.mask,
            else => null,
        };
    }

    pub fn write(self: *Mi, offset: u32, value: u32) bool {
        switch (offset) {
            0x00 => {
                if (value & (1 << 11) != 0) self.pending &= ~dp_bit;
                self.mode = value;
            },
            0x04 => {},
            0x0C => self.writeMask(value),
            else => return false,
        }
        return true;
    }

    pub fn writeMask(self: *Mi, value: u32) void {
        var bit: u5 = 0;
        while (bit < 6) : (bit += 1) {
            const shift: u5 = bit * 2;
            const clear = @as(u32, 1) << shift;
            const set = clear << 1;
            const flag = @as(u32, 1) << bit;
            if (value & set != 0) self.mask |= flag else if (value & clear != 0) self.mask &= ~flag;
        }
    }

    pub fn sync(self: *const Mi, cop0: *cop0_mod.Cop0) void {
        if (self.pending & self.mask != 0) cop0.cause |= cause_line else cop0.cause &= ~cause_line;
    }
};
