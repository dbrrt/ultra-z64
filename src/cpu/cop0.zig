//! Coprocessor 0 registers, exception entry, and the Count clock.
//! Coprocessor 1 enable is Status bit 29 so post-boot 0x34000000 is CU0|CU1|FR.
//! Bit 28 is CU0 and is ignored while the machine stays in kernel mode.

pub const Code = enum(u5) {
    int = 0,
    mod = 1,
    tlbl = 2,
    tlbs = 3,
    adel = 4,
    ades = 5,
    sys = 8,
    bp = 9,
    ri = 10,
    cpu = 11,
    ov = 12,
    tr = 13,
    fpe = 15,
};

pub const Cop0 = struct {
    index: u64 = 0,
    random: u64 = 31,
    entry_lo0: u64 = 0,
    entry_lo1: u64 = 0,
    context: u64 = 0,
    page_mask: u64 = 0,
    wired: u64 = 0,
    bad_vaddr: u64 = 0,
    count: u64 = 0,
    entry_hi: u64 = 0,
    compare: u64 = 0,
    status: u64 = 0,
    cause: u64 = 0,
    epc: u64 = 0,
    config: u64 = 0,
    lladdr: u64 = 0,
    watch_lo: u64 = 0,
    watch_hi: u64 = 0,
    xcontext: u64 = 0,
    parity: u64 = 0,
    tag_lo: u64 = 0,
    tag_hi: u64 = 0,
    error_epc: u64 = 0,

    pub const prid: u64 = 0x00000B22;
    pub const status_reset: u64 = 0x00400004;
    pub const config_reset: u64 = 0x7006E463;
    pub const general_vector: u64 = 0x80000180;
    pub const boot_vector: u64 = 0xBFC00380;
    /// Bits that exist on Status. A write of any other bit stores zero.
    pub const status_mask: u64 = 0xFE70FFFF;
    pub const cu1: u64 = 1 << 29;
    const timer_bit: u64 = 1 << 15;
    const cause_software: u64 = 0x300;
    const branch_delay_bit: u64 = 1 << 31;

    pub fn reset(self: *Cop0) void {
        self.* = .{};
        self.status = status_reset;
        self.config = config_reset;
    }

    pub fn read(self: *const Cop0, number: u5, wide: bool) ?u64 {
        const full = self.raw(number) orelse return null;
        if (wide) return full;
        return sext32(@truncate(full));
    }

    pub const Move = enum { ok, absent, stop };

    pub fn write(self: *Cop0, number: u5, value: u64, wide: bool) Move {
        if (self.raw(number) == null) return .absent;
        if (number == 15) return .ok;
        const stored: u64 = if (wide) value else sext32(@truncate(value));
        if (number == 6 and stored > 31) return .stop;
        switch (number) {
            6 => {
                self.wired = stored;
                self.random = 31;
            },
            11 => {
                self.compare = stored;
                self.cause &= ~timer_bit;
            },
            12 => self.status = stored & status_mask,
            13 => self.cause = (self.cause & ~cause_software) | (stored & cause_software),
            else => self.store(number, stored),
        }
        return .ok;
    }

    /// Returns the vector, or null when the exception level or the error level is already set.
    pub fn raise(self: *Cop0, code: Code, restart: u64, in_delay: bool, bad_vaddr: ?u64, ce: u2, vector_override: ?u64) ?u64 {
        if (self.status & 0x6 != 0) return null;
        self.epc = restart;
        if (in_delay) self.cause |= branch_delay_bit else self.cause &= ~branch_delay_bit;
        self.cause = (self.cause & ~@as(u64, 0x7C)) | (@as(u64, @intFromEnum(code)) << 2);
        if (code == .cpu) {
            self.cause = (self.cause & ~@as(u64, 0x30000000)) | (@as(u64, ce) << 28);
        }
        if (bad_vaddr) |addr| self.bad_vaddr = addr;
        self.status |= 2;
        return vector_override orelse self.vector();
    }

    pub fn refillVector(self: *const Cop0, extended: bool) u64 {
        const bev = self.status & (1 << 22) != 0;
        if (self.status & 2 != 0) return self.vector();
        if (extended) return if (bev) 0xBFC00280 else 0x80000080;
        return if (bev) 0xBFC00200 else 0x80000000;
    }

    pub fn noteTlb(self: *Cop0, addr: u64) void {
        self.bad_vaddr = addr;
        const asid = self.entry_hi & 0xFF;
        const region = (addr >> 62) & 3;
        self.entry_hi = (region << 62) | (addr & 0xFFFFFFFFFFFFE000) | asid;
        const badvpn2 = (addr >> 13) & 0x7FFFF;
        self.context = (self.context & 0xFFFFFFFFFF800000) | (badvpn2 << 4);
        const xvpn = (addr >> 13) & 0x7FFFFFF;
        self.xcontext = (self.xcontext & 0xFFFFFFFE00000000) | (region << 31) | (xvpn << 4);
    }

    pub fn eret(self: *Cop0) u64 {
        self.cause &= ~branch_delay_bit;
        if (self.status & 4 != 0) {
            self.status &= ~@as(u64, 4);
            return self.error_epc;
        }
        self.status &= ~@as(u64, 2);
        return self.epc;
    }

    pub fn retire(self: *Cop0) void {
        const low: u32 = @truncate(self.count);
        const next = low +% 1;
        self.count = (self.count & 0xFFFFFFFF00000000) | next;
        if (next == @as(u32, @truncate(self.compare))) self.cause |= timer_bit;
        const wired: u32 = @truncate(self.wired & 31);
        var random: u32 = @truncate(self.random & 31);
        if (wired >= 31 or random <= wired) {
            random = 31;
        } else {
            random -= 1;
        }
        self.random = random;
    }

    /// Retires left before Count meets Compare. The retire with this number raises the timer.
    pub fn untilTimer(self: *const Cop0) u64 {
        const gap = @as(u32, @truncate(self.compare)) -% @as(u32, @truncate(self.count));
        return if (gap == 0) 1 << 32 else gap;
    }

    /// The same Count and Random as `retires` calls to `retire`. The caller keeps the count below `untilTimer`.
    pub fn retireMany(self: *Cop0, retires: u32) void {
        if (retires == 0) return;
        const low: u32 = @truncate(self.count);
        self.count = (self.count & 0xFFFFFFFF00000000) | (low +% retires);
        const wired: u32 = @truncate(self.wired & 31);
        const random: u32 = @truncate(self.random & 31);
        // Below Wired the first retire reloads 31. From there Random walks down to Wired and wraps.
        const from: u32 = if (random < wired) 31 else random;
        const left = if (random < wired) retires - 1 else retires;
        const span = 32 - wired;
        self.random = 31 - ((31 - from) + left % span) % span;
    }

    pub fn interruptReady(self: *const Cop0) bool {
        const pending = (self.cause & self.status) & 0xFF00;
        return self.status & 1 != 0 and pending != 0 and self.status & 0x6 == 0;
    }

    pub fn vector(self: *const Cop0) u64 {
        return if (self.status & (1 << 22) != 0) boot_vector else general_vector;
    }

    pub fn excCode(self: *const Cop0) u5 {
        return @truncate((self.cause >> 2) & 31);
    }

    pub fn branchDelay(self: *const Cop0) bool {
        return self.cause & branch_delay_bit != 0;
    }

    fn raw(self: *const Cop0, number: u5) ?u64 {
        return switch (number) {
            0 => self.index,
            1 => self.random,
            2 => self.entry_lo0,
            3 => self.entry_lo1,
            4 => self.context,
            5 => self.page_mask,
            6 => self.wired,
            8 => self.bad_vaddr,
            9 => self.count,
            10 => self.entry_hi,
            11 => self.compare,
            12 => self.status,
            13 => self.cause,
            14 => self.epc,
            15 => prid,
            16 => self.config,
            17 => self.lladdr,
            18 => self.watch_lo,
            19 => self.watch_hi,
            20 => self.xcontext,
            26 => self.parity,
            28 => self.tag_lo,
            29 => self.tag_hi,
            30 => self.error_epc,
            else => null,
        };
    }

    fn store(self: *Cop0, number: u5, value: u64) void {
        switch (number) {
            0 => self.index = value,
            1 => self.random = value,
            2 => self.entry_lo0 = value,
            3 => self.entry_lo1 = value,
            4 => self.context = value,
            5 => self.page_mask = value,
            6 => self.wired = value,
            8 => self.bad_vaddr = value,
            9 => self.count = value,
            10 => self.entry_hi = value,
            14 => self.epc = value,
            16 => self.config = value,
            17 => self.lladdr = value,
            18 => self.watch_lo = value,
            19 => self.watch_hi = value,
            20 => self.xcontext = value,
            26 => self.parity = value,
            28 => self.tag_lo = value,
            29 => self.tag_hi = value,
            30 => self.error_epc = value,
            else => {},
        }
    }
};

fn sext32(value: u32) u64 {
    return @bitCast(@as(i64, @as(i32, @bitCast(value))));
}
