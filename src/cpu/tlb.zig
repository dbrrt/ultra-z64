//! 32-entry TLB. kseg0 and kseg1 stay direct. The other segments walk these entries.

const cop0_mod = @import("cop0.zig");
const Cop0 = cop0_mod.Cop0;

pub const Look = union(enum) {
    physical: u32,
    address_error,
    miss,
    invalid,
    modification,
    conflict,
};

pub const Tlb = struct {
    entries: [32]Slot = @splat(.{}),
    /// Recent successful walks. A write clears them so a rewritten page is seen at once.
    cache: [4]Slot = @splat(.{}),
    cache_next: u2 = 0,

    const Slot = struct {
        present: bool = false,
        page_mask: u64 = 0,
        entry_hi: u64 = 0,
        entry_lo0: u64 = 0,
        entry_lo1: u64 = 0,
        global: bool = false,
    };

    pub fn read(self: *const Tlb, cop0: *Cop0, index: u5) void {
        const slot = self.entries[index];
        cop0.page_mask = slot.page_mask;
        cop0.entry_hi = slot.entry_hi;
        var lo0 = slot.entry_lo0;
        var lo1 = slot.entry_lo1;
        if (slot.global) {
            lo0 |= 1;
            lo1 |= 1;
        } else {
            lo0 &= ~@as(u64, 1);
            lo1 &= ~@as(u64, 1);
        }
        cop0.entry_lo0 = lo0;
        cop0.entry_lo1 = lo1;
    }

    /// False when the page mask is not one this wave accepts.
    pub fn write(self: *Tlb, cop0: *const Cop0, index: u5) bool {
        if (!legalMask(cop0.page_mask)) return false;
        const lo0 = cop0.entry_lo0;
        const lo1 = cop0.entry_lo1;
        self.entries[index] = .{
            .present = true,
            .page_mask = cop0.page_mask,
            .entry_hi = cop0.entry_hi,
            .entry_lo0 = lo0,
            .entry_lo1 = lo1,
            .global = lo0 & 1 != 0 and lo1 & 1 != 0,
        };
        self.cache = @splat(.{});
        return true;
    }

    pub fn probe(self: *const Tlb, cop0: *const Cop0) union(enum) { hit: u5, miss, conflict } {
        const asid: u8 = @truncate(cop0.entry_hi);
        var found: ?u5 = null;
        for (&self.entries, 0..) |*slot, index| {
            if (!matches(slot, cop0.entry_hi, asid)) continue;
            if (found != null) return .conflict;
            found = @intCast(index);
        }
        return if (found) |index| .{ .hit = index } else .miss;
    }

    pub fn lookup(self: *Tlb, cop0: *const Cop0, addr: u64, store: bool) Look {
        const status = cop0.status;
        const flat = fold32(addr);
        if (isDirect(flat)) {
            if (rejectsKernel(status, addr)) return .address_error;
            return .{ .physical = @intCast(flat & 0x1FFFFFFF) };
        }
        if (flat <= 0xFFFFFFFF and flat >= 0xC0000000) {
            if (rejectsKernel(status, flat)) return .address_error;
            return self.walk(cop0, flat, store);
        }
        if (flat <= 0x7FFFFFFF) return self.walk(cop0, flat, store);

        const region: u2 = @truncate(addr >> 62);
        if (region == 2) {
            if (!inKernel(status) or status & (1 << 7) == 0) return .address_error;
            if ((addr >> 32) & 0x07FFFFFF != 0) return .address_error;
            return .{ .physical = @truncate(addr) };
        }
        if (!allows64(status, region)) return .address_error;
        return self.walk(cop0, addr, store);
    }

    fn walk(self: *Tlb, cop0: *const Cop0, addr: u64, store: bool) Look {
        const asid: u8 = @truncate(cop0.entry_hi);
        for (&self.cache) |*slot| {
            if (!matches(slot, addr, asid)) continue;
            return translate(slot, addr, store);
        }
        var found: ?*const Slot = null;
        for (&self.entries) |*slot| {
            if (!matches(slot, addr, asid)) continue;
            if (found != null) return .conflict;
            found = slot;
        }
        const slot = found orelse return .miss;
        const seen = translate(slot, addr, store);
        if (seen == .physical) {
            self.cache[self.cache_next] = slot.*;
            self.cache_next +%= 1;
        }
        return seen;
    }
};

fn translate(slot: *const Tlb.Slot, addr: u64, store: bool) Look {
    const field: u12 = @truncate(slot.page_mask >> 13);
    const page_size = (@as(u64, field) + 1) << 12;
    const odd = addr & page_size != 0;
    const lo = if (odd) slot.entry_lo1 else slot.entry_lo0;
    if (lo & 2 == 0) return .invalid;
    if (store and lo & 4 == 0) return .modification;
    const pfn = (lo >> 6) & 0xFFFFF;
    const offset = addr & (page_size - 1);
    const phys = ((pfn << 12) & ~(page_size - 1)) | offset;
    if (phys > 0xFFFFFFFF) return .conflict;
    return .{ .physical = @intCast(phys) };
}

fn fold32(addr: u64) u64 {
    const hi = addr >> 32;
    const bit31 = (addr >> 31) & 1;
    if (hi == 0xFFFFFFFF and bit31 == 1) return addr & 0xFFFFFFFF;
    return addr;
}

fn isDirect(addr: u64) bool {
    return addr >= 0x80000000 and addr <= 0xBFFFFFFF;
}

pub fn inKernel(status: u64) bool {
    return status & 6 != 0 or (status >> 3) & 3 == 0;
}

fn rejectsKernel(status: u64, addr: u64) bool {
    _ = addr;
    if (inKernel(status)) return false;
    return true;
}

fn allows64(status: u64, region: u2) bool {
    const ksu = (status >> 3) & 3;
    const kernel = inKernel(status);
    return switch (region) {
        0 => kernel or (ksu == 2 and status & (1 << 5) != 0) or (ksu == 1 and status & (1 << 6) != 0),
        1 => (kernel or ksu == 1) and status & (1 << 6) != 0,
        3 => kernel and status & (1 << 7) != 0,
        2 => false,
    };
}

fn legalMask(page_mask: u64) bool {
    if (page_mask & ~@as(u64, 0x01FFE000) != 0) return false;
    const field: u12 = @truncate(page_mask >> 13);
    return switch (field) {
        0x000, 0x003, 0x00F, 0x03F, 0x0FF, 0x3FF, 0xFFF => true,
        else => false,
    };
}

fn matches(slot: *const Tlb.Slot, addr: u64, asid: u8) bool {
    if (!slot.present) return false;
    // 32-bit kernel addresses are stored sign-extended. Compare the folded
    // VPN so a kseg3 overlay such as 0xE0000000 still hits its TLB entry.
    const left = fold32(addr);
    const right = fold32(slot.entry_hi);
    const field: u64 = (slot.page_mask >> 13) & 0xFFF;
    const vpn_mask = ~((field << 13) | 0x1FFF);
    if ((left & vpn_mask) != (right & vpn_mask)) return false;
    const addr_region: u2 = @truncate(left >> 62);
    const entry_region: u2 = @truncate(right >> 62);
    if (addr_region != entry_region) return false;
    if (slot.global) return true;
    return @as(u8, @truncate(slot.entry_hi)) == asid;
}
