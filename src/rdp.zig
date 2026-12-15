//! RDP command port. A list becomes a trace. Fill and copy rectangles paint.
//! A one-cycle textured triangle, with no depth, paints nearest 16-bit texels.

const std = @import("std");
const mi_mod = @import("mi.zig");
const machine_mod = @import("machine.zig");
const vi_mod = @import("vi.zig");

pub const port_base: u32 = 0x04100000;
pub const port_end: u32 = 0x04200000;
pub const span_base: u32 = 0x04200000;

pub const Command = struct {
    op: u6,
    at: u32,
    len: u32,
};

const Tile = struct {
    format: u3 = 0,
    size: u2 = 0,
    line: u16 = 0,
    address: u16 = 0,
    palette: u4 = 0,
    clamp_s: bool = false,
    clamp_t: bool = false,
    mirror_s: bool = false,
    mirror_t: bool = false,
    mask_s: u4 = 0,
    mask_t: u4 = 0,
    shift_s: u4 = 0,
    shift_t: u4 = 0,
};

const Bounds = struct {
    ulx: i32,
    uly: i32,
    lrx: i32,
    lry: i32,
};

pub const Rdp = struct {
    allocator: std.mem.Allocator,
    start: u32 = 0,
    end: u32 = 0,
    current: u32 = 0,
    xbus: bool = false,
    freeze: bool = false,
    flush: bool = false,
    start_pending: bool = false,
    pipe_busy: bool = false,
    commands: std.ArrayList(Command) = .empty,
    words: std.ArrayList(u64) = .empty,
    span: [4]u32 = .{ 0, 0, 0, 0 },
    color_set: bool = false,
    color_format: u3 = 0,
    color_size: u2 = 0,
    color_width: u32 = 1,
    color_addr: u32 = 0,
    fill_color: u32 = 0,
    scissor_ulx: u12 = 0,
    scissor_uly: u12 = 0,
    scissor_lrx: u12 = 0,
    scissor_lry: u12 = 0,
    modes: u64 = 0,
    tiles: [8]Tile = [_]Tile{.{}} ** 8,
    tex_set: bool = false,
    tex_format: u3 = 0,
    tex_size: u2 = 0,
    tex_width: u32 = 1,
    tex_addr: u32 = 0,
    tmem: [4096]u8 = .{0} ** 4096,

    pub fn deinit(self: *Rdp) void {
        self.commands.deinit(self.allocator);
        self.words.deinit(self.allocator);
        self.commands = .empty;
        self.words = .empty;
    }

    pub fn readReg(self: *const Rdp, offset: u32) u32 {
        return switch (offset) {
            0x00 => self.start,
            0x04 => self.end,
            0x08 => self.current,
            0x0C => self.status(),
            else => 0,
        };
    }

    pub fn writeReg(self: *Rdp, offset: u32, value: u32, rdram: []u8, dmem: []const u8, mi: *mi_mod.Mi) Error!void {
        switch (offset) {
            0x00 => {
                self.start = value & 0xFFFFF8;
                self.start_pending = true;
            },
            0x04 => try self.writeEnd(value, rdram, dmem, mi),
            0x08, 0x10, 0x14, 0x18, 0x1C => {},
            0x0C => try self.writeStatus(value, rdram, dmem, mi),
            else => return error.Range,
        }
    }

    pub fn readSpan(self: *const Rdp, offset: u32) ?u32 {
        if (offset >= 0x10 or offset & 3 != 0) return null;
        return self.span[offset / 4];
    }

    pub fn writeSpan(self: *Rdp, offset: u32, value: u32) bool {
        if (offset >= 0x10 or offset & 3 != 0) return false;
        self.span[offset / 4] = value;
        return true;
    }

    fn status(self: *const Rdp) u32 {
        var word: u32 = 0;
        if (self.xbus) word |= 1;
        if (self.freeze) word |= 2;
        if (self.flush) word |= 4;
        if (self.pipe_busy) word |= 1 << 5;
        if (self.start_pending) word |= 1 << 10;
        return word;
    }

    fn writeEnd(self: *Rdp, value: u32, rdram: []u8, dmem: []const u8, mi: *mi_mod.Mi) Error!void {
        const requested = value & 0xFFFFF8;
        if (self.freeze) {
            self.end = requested;
            return;
        }
        if (self.flush) {
            self.end = requested;
            self.current = requested;
            self.start_pending = false;
            return;
        }
        const from = if (self.start_pending) self.start else self.current;
        if (requested < from) return error.Range;
        try self.preflight(from, requested, rdram, dmem);
        self.end = requested;
        try self.commit(from, requested, rdram, dmem, mi);
        self.current = requested;
        self.start_pending = false;
    }

    fn writeStatus(self: *Rdp, value: u32, rdram: []u8, dmem: []const u8, mi: *mi_mod.Mi) Error!void {
        applyPair(value, 0, 1, &self.xbus);
        const was_frozen = self.freeze;
        applyPair(value, 2, 3, &self.freeze);
        applyPair(value, 4, 5, &self.flush);
        if (self.flush) {
            self.current = self.end;
            self.start_pending = false;
            return;
        }
        if (was_frozen and !self.freeze) {
            self.transfer(rdram, dmem, mi) catch |err| {
                self.freeze = true;
                return err;
            };
        }
    }

    fn transfer(self: *Rdp, rdram: []u8, dmem: []const u8, mi: *mi_mod.Mi) Error!void {
        const from = if (self.start_pending) self.start else self.current;
        if (self.end < from) return error.Range;
        try self.preflight(from, self.end, rdram, dmem);
        try self.commit(from, self.end, rdram, dmem, mi);
        self.current = self.end;
        self.start_pending = false;
    }

    fn preflight(self: *const Rdp, from: u32, to: u32, rdram: []const u8, dmem: []const u8) Error!void {
        var at = from;
        while (at < to) {
            if (to - at < 8) return error.Short;
            const first = try self.wordAt(at, rdram, dmem);
            const nbytes = wordsOf(@truncate(first >> 56)) * 8;
            if (to - at < nbytes) return error.Short;
            var step: u32 = 8;
            while (step < nbytes) : (step += 8) _ = try self.wordAt(at + step, rdram, dmem);
            at += nbytes;
        }
    }

    fn commit(self: *Rdp, from: u32, to: u32, rdram: []u8, dmem: []const u8, mi: *mi_mod.Mi) Error!void {
        var at = from;
        while (at < to) {
            const first = try self.wordAt(at, rdram, dmem);
            const op: u6 = @truncate(first >> 56);
            const len = wordsOf(op);
            const origin: u32 = @intCast(self.words.items.len);
            var index: u32 = 0;
            while (index < len) : (index += 1) {
                try self.words.append(self.allocator, try self.wordAt(at + index * 8, rdram, dmem));
            }
            try self.commands.append(self.allocator, .{ .op = op, .at = origin, .len = len });
            if (op == 0x29) {
                self.pipe_busy = false;
                mi.pending |= mi_mod.Mi.dp_bit;
            } else self.pipe_busy = true;
            try apply(self, op, self.words.items[origin..][0..len], rdram);
            at += len * 8;
        }
    }

    fn wordAt(self: *const Rdp, addr: u32, rdram: []const u8, dmem: []const u8) Error!u64 {
        if (self.xbus) {
            const off = dmemOffset(addr) orelse return error.Range;
            if (@as(u64, off) + 8 > dmem.len) return error.Range;
            return std.mem.readInt(u64, dmem[off..][0..8], .big);
        }
        if (@as(u64, addr) + 8 > rdram.len) return error.Range;
        return std.mem.readInt(u64, rdram[addr..][0..8], .big);
    }
};

pub const Error = error{ Short, Range, OutOfMemory, Refused };

pub fn wordsOf(op: u6) u32 {
    if (op >= 0x08 and op <= 0x0F) {
        var n: u32 = 4;
        if (op & 4 != 0) n += 8;
        if (op & 2 != 0) n += 8;
        if (op & 1 != 0) n += 2;
        return n;
    }
    if (op == 0x24 or op == 0x25) return 2;
    return 1;
}

pub fn corner(word: u64, shift: u6) u12 {
    return @truncate(word >> shift);
}

fn apply(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    const word = words[0];
    switch (op) {
        0x08...0x0F => try paintTriangle(self, op, words, rdram),
        0x24, 0x25, 0x36 => try paint(self, op, words, rdram),
        0x2D => {
            self.scissor_ulx = corner(word, 44);
            self.scissor_uly = corner(word, 32);
            self.scissor_lrx = corner(word, 12);
            self.scissor_lry = corner(word, 0);
        },
        0x2F => self.modes = word,
        0x33 => try loadBlock(self, word, rdram),
        0x34 => try loadTile(self, word, rdram),
        0x35 => storeTile(self, word),
        0x37 => self.fill_color = @truncate(word),
        0x3D => storeTexture(self, word),
        0x3F => storeColor(self, word),
        else => {},
    }
}

fn storeColor(self: *Rdp, word: u64) void {
    self.color_set = true;
    self.color_format = @truncate(word >> 53);
    self.color_size = @truncate(word >> 51);
    self.color_width = (@as(u32, @truncate(word >> 32)) & 0x3FF) + 1;
    self.color_addr = @as(u32, @truncate(word)) & 0xFFFFFF;
}

fn storeTexture(self: *Rdp, word: u64) void {
    self.tex_set = true;
    self.tex_format = @truncate(word >> 53);
    self.tex_size = @truncate(word >> 51);
    self.tex_width = (@as(u32, @truncate(word >> 32)) & 0x3FF) + 1;
    self.tex_addr = @as(u32, @truncate(word)) & 0xFFFFFF;
}

fn storeTile(self: *Rdp, word: u64) void {
    const index: u3 = @truncate(word >> 24);
    self.tiles[index] = .{
        .format = @truncate(word >> 53),
        .size = @truncate(word >> 51),
        .line = @as(u16, @truncate(word >> 41)) & 0x1FF,
        .address = @as(u16, @truncate(word >> 32)) & 0x1FF,
        .palette = @truncate(word >> 20),
        .clamp_t = ((word >> 19) & 1) == 1,
        .mirror_t = ((word >> 18) & 1) == 1,
        .mask_t = @truncate(word >> 14),
        .shift_t = @truncate(word >> 10),
        .clamp_s = ((word >> 9) & 1) == 1,
        .mirror_s = ((word >> 8) & 1) == 1,
        .mask_s = @truncate(word >> 4),
        .shift_s = @truncate(word),
    };
}

const Span = struct { s: i32, t: i32, x: i32, y: i32 };

fn paintTriangle(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    const cycle: u2 = @truncate(self.modes >> 52);
    if (cycle != 0 or op & 2 == 0 or op & 1 != 0) return;
    if (!self.color_set or self.color_format != 0 or self.color_size != 2) return error.Refused;
    const header = words[0];
    const tile = self.tiles[@as(u3, @truncate(header >> 48))];
    if (!plain(tile)) return error.Refused;
    const tex_at: usize = 4 + if (op & 4 != 0) @as(usize, 8) else 0;
    if (words.len < tex_at + 6) return error.Short;
    const yh = fixed14(header, 32);
    const ym = fixed14(header, 16);
    const yl = fixed14(header, 0);
    const xh = fixed16(words[2], true);
    const xm = fixed16(words[3], true);
    const xl = fixed16(words[1], true);
    const dxh = fixed16(words[2], false);
    const dxm = fixed16(words[3], false);
    const dxl = fixed16(words[1], false);
    if ((yh | ym | yl) & 3 != 0) return error.Refused;
    if ((xh | xm | xl | dxh | dxm | dxl) & 0xFFFF != 0) return error.Refused;
    const s_base = fixed16(words[tex_at], false);
    const dsdx = fixed16(words[tex_at + 1], false);
    const dsdy = fixed16(words[tex_at + 2], false);
    const t_base = fixed16(words[tex_at + 3], false);
    const dtdx = fixed16(words[tex_at + 4], false);
    const dtdy = fixed16(words[tex_at + 5], false);
    const y0 = yh >> 2;
    const y1 = yl >> 2;
    const ym_px = ym >> 2;
    const xh_left = (header >> 55) & 1 == 1;
    var covered_span: [64]Span = undefined;
    var count: usize = 0;
    var y = y0;
    var row_s = s_base;
    var row_t = t_base;
    var walk_xh = xh;
    var walk_xm = xm;
    var walk_xl = xl;
    while (y < y1) : (y += 1) {
        const major = walk_xh >> 16;
        const minor = if (y < ym_px) walk_xm >> 16 else walk_xl >> 16;
        const left = if (xh_left) major else minor;
        const right = if (xh_left) minor else major;
        var x = left;
        var s = row_s;
        var t = row_t;
        while (x < right) : (x += 1) {
            if (inside(self, x, y)) {
                if (count == covered_span.len) return error.Refused;
                if (sample(&self.tmem, tile, s >> 16, t >> 16) == null) return error.Refused;
                if (dest(self, x, y, 2, rdram.len) == null) return error.Refused;
                covered_span[count] = .{ .s = s, .t = t, .x = x, .y = y };
                count += 1;
            }
            s += dsdx;
            t += dtdx;
        }
        walk_xh += dxh;
        walk_xm += dxm;
        walk_xl += dxl;
        row_s += dsdy;
        row_t += dtdy;
    }
    for (covered_span[0..count]) |span| {
        const at = dest(self, span.x, span.y, 2, rdram.len).?;
        const texel = sample(&self.tmem, tile, span.s >> 16, span.t >> 16).?;
        std.mem.writeInt(u16, rdram[at..][0..2], texel, .big);
    }
}

fn fixed14(word: u64, shift: u6) i32 {
    const raw: u32 = @truncate((word >> shift) & 0x3FFF);
    if (raw & 0x2000 != 0) return @as(i32, @intCast(raw)) - 0x4000;
    return @intCast(raw);
}

fn fixed16(word: u64, high: bool) i32 {
    const bits: u32 = if (high) @truncate(word >> 32) else @truncate(word);
    return @bitCast(bits);
}

fn paint(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    const kind: u2 = @truncate(self.modes >> 52);
    if (kind == 0 or kind == 1) return;
    if (!self.color_set) return;
    if (kind == 3) return fill(self, words[0], rdram);
    if (op == 0x36) return error.Refused;
    return copy(self, op, words, rdram);
}

fn fill(self: *Rdp, word: u64, rdram: []u8) Error!void {
    if (self.color_format != 0) return error.Refused;
    const bpp: u32 = switch (self.color_size) {
        2 => 2,
        3 => 4,
        else => return error.Refused,
    };
    const bounds = covered(word) orelse return;
    if (!try fits(self, bounds, bpp, rdram.len)) return error.Refused;
    var y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            const at = dest(self, x, y, bpp, rdram.len).?;
            if (bpp == 2) {
                const color: u16 = if ((@as(u32, @intCast(x)) & 1) == 0)
                    @truncate(self.fill_color >> 16)
                else
                    @truncate(self.fill_color);
                std.mem.writeInt(u16, rdram[at..][0..2], color, .big);
            } else std.mem.writeInt(u32, rdram[at..][0..4], self.fill_color, .big);
        }
    }
}

fn copy(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    if (words.len < 2) return error.Short;
    if (self.color_format != 0 or self.color_size != 2) return error.Refused;
    if (((self.modes >> 51) & 1) == 1 or ((self.modes >> 47) & 1) == 1 or (self.modes & 1) == 1) return error.Refused;
    const tile = self.tiles[@as(u3, @truncate(words[0] >> 24))];
    if (!plain(tile)) return error.Refused;
    const second = words[1];
    const s_raw: u16 = @truncate(second >> 48);
    const t_raw: u16 = @truncate(second >> 32);
    const dsdx: u16 = @truncate(second >> 16);
    const dtdy: u16 = @truncate(second);
    if (dsdx != 0x1000 or dtdy != 0x0400) return error.Refused;
    if ((s_raw & 0x801F) != 0 or (t_raw & 0x801F) != 0) return error.Refused;
    const s0: i32 = @intCast((s_raw >> 5) & 0x3FF);
    const t0: i32 = @intCast((t_raw >> 5) & 0x3FF);
    const flip = op == 0x25;
    const bounds = covered(words[0]) orelse return;
    if (!try fits(self, bounds, 2, rdram.len)) return error.Refused;
    var y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            const texel = sample(&self.tmem, tile, texelS(flip, s0, x, y, bounds), texelT(flip, t0, x, y, bounds)) orelse return error.Refused;
            _ = texel;
        }
    }
    y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            const at = dest(self, x, y, 2, rdram.len).?;
            const texel = sample(&self.tmem, tile, texelS(flip, s0, x, y, bounds), texelT(flip, t0, x, y, bounds)).?;
            std.mem.writeInt(u16, rdram[at..][0..2], texel, .big);
        }
    }
}

fn texelS(flip: bool, s0: i32, x: i32, y: i32, bounds: Bounds) i32 {
    return s0 + if (flip) (y - bounds.uly) else (x - bounds.ulx);
}

fn texelT(flip: bool, t0: i32, x: i32, y: i32, bounds: Bounds) i32 {
    return t0 + if (flip) (x - bounds.ulx) else (y - bounds.uly);
}

fn fits(self: *const Rdp, bounds: Bounds, bpp: u32, len: usize) Error!bool {
    var y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            if (dest(self, x, y, bpp, len) == null) return error.Refused;
        }
    }
    return true;
}

fn loadBlock(self: *Rdp, word: u64, rdram: []const u8) Error!void {
    const tile = self.tiles[@as(u3, @truncate(word >> 24))];
    if (!self.tex_set or self.tex_format != 0 or self.tex_size != 2 or !plain(tile)) return error.Refused;
    const uls: u32 = corner(word, 44);
    const ult: u32 = corner(word, 32);
    const lrs: u32 = corner(word, 12);
    const dxt: u32 = corner(word, 0);
    if (dxt != 0 or lrs < uls) return error.Refused;
    const count = lrs - uls + 1;
    if (count > 2048) return error.Refused;
    const start = @as(u64, self.tex_addr) + (@as(u64, ult) * self.tex_width + uls) * 2;
    const nbytes = @as(u64, count) * 2;
    if (start + nbytes > rdram.len) return error.Refused;
    const origin = @as(u64, tile.address) * 8;
    if (origin + nbytes > self.tmem.len) return error.Refused;
    const from: usize = @intCast(start);
    const to: usize = @intCast(origin);
    const len: usize = @intCast(nbytes);
    @memcpy(self.tmem[to..][0..len], rdram[from..][0..len]);
}

fn loadTile(self: *Rdp, word: u64, rdram: []const u8) Error!void {
    const tile = self.tiles[@as(u3, @truncate(word >> 24))];
    if (!self.tex_set or self.tex_format != 0 or self.tex_size != 2 or !plain(tile)) return error.Refused;
    const uls = corner(word, 44);
    const ult = corner(word, 32);
    const lrs = corner(word, 12);
    const lrt = corner(word, 0);
    if (((@as(u16, uls) | ult | lrs | lrt) & 3) != 0) return error.Refused;
    const sl: i32 = @intCast(uls >> 2);
    const tl: i32 = @intCast(ult >> 2);
    const sh: i32 = @intCast(lrs >> 2);
    const th: i32 = @intCast(lrt >> 2);
    if (sh < sl or th < tl) return error.Refused;
    const row_texels: u32 = @intCast(sh - sl + 1);
    const rows: u32 = @intCast(th - tl + 1);
    if (rows > 2048 or row_texels > 2048) return error.Refused;
    if (rows > 1 and (tile.line == 0 or @as(u32, tile.line) * 8 < row_texels * 2)) return error.Refused;
    var t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src = imageAt(self.tex_addr, self.tex_width, s, t);
            const dst = tileAt(tile, s - sl, t - tl);
            if (src + 2 > rdram.len or dst + 2 > self.tmem.len) return error.Refused;
        }
    }
    t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src: usize = @intCast(imageAt(self.tex_addr, self.tex_width, s, t));
            const dst: usize = @intCast(tileAt(tile, s - sl, t - tl));
            @memcpy(self.tmem[dst..][0..2], rdram[src..][0..2]);
        }
    }
}

fn imageAt(addr: u32, width: u32, s: i32, t: i32) u64 {
    return @as(u64, addr) + (@as(u64, @intCast(t)) * width + @as(u64, @intCast(s))) * 2;
}

fn tileAt(tile: Tile, s: i32, t: i32) u64 {
    return @as(u64, tile.address) * 8 + @as(u64, @intCast(t)) * @as(u64, tile.line) * 8 + @as(u64, @intCast(s)) * 2;
}

fn plain(tile: Tile) bool {
    return tile.format == 0 and tile.size == 2 and tile.palette == 0 and
        !tile.clamp_s and !tile.clamp_t and !tile.mirror_s and !tile.mirror_t and
        tile.mask_s == 0 and tile.mask_t == 0 and tile.shift_s == 0 and tile.shift_t == 0;
}

fn sample(tmem: *const [4096]u8, tile: Tile, s: i32, t: i32) ?u16 {
    if (s < 0 or t < 0) return null;
    if (t > 0 and tile.line == 0) return null;
    const at = tileAt(tile, s, t);
    if (at + 2 > tmem.len) return null;
    const start: usize = @intCast(at);
    return std.mem.readInt(u16, tmem[start..][0..2], .big);
}

fn covered(word: u64) ?Bounds {
    const ulx = edge(corner(word, 12), false);
    const uly = edge(corner(word, 0), false);
    const lrx = edge(corner(word, 44), true);
    const lry = edge(corner(word, 32), true);
    if (lrx < ulx or lry < uly) return null;
    return .{ .ulx = ulx, .uly = uly, .lrx = lrx, .lry = lry };
}

fn edge(raw: u12, ceil_edge: bool) i32 {
    const whole: i32 = @intCast(raw >> 2);
    if (ceil_edge and (raw & 3) != 0) return whole + 1;
    return whole;
}

fn inside(self: *const Rdp, x: i32, y: i32) bool {
    const x0 = edge(self.scissor_ulx, false);
    const x1 = edge(self.scissor_lrx, true);
    const y0 = edge(self.scissor_uly, false);
    const y1 = edge(self.scissor_lry, true);
    return x >= x0 and x <= x1 and y >= y0 and y < y1;
}

fn dest(self: *const Rdp, x: i32, y: i32, bpp: u32, len: usize) ?usize {
    if (x < 0 or y < 0) return null;
    const at = @as(u64, self.color_addr) + (@as(u64, @intCast(y)) * self.color_width + @as(u64, @intCast(x))) * bpp;
    if (at + bpp > len) return null;
    return @intCast(at);
}

fn applyPair(value: u32, clear_bit: u5, set_bit: u5, flag: *bool) void {
    const clear = (value & (@as(u32, 1) << clear_bit)) != 0;
    const set = (value & (@as(u32, 1) << set_bit)) != 0;
    if (set != clear) flag.* = set;
}

fn dmemOffset(addr: u32) ?u32 {
    if (addr < 0x1000) return addr;
    if (addr >= 0x04000000 and addr < 0x04001000) return addr - 0x04000000;
    return null;
}

fn fresh() !machine_mod.Machine {
    return machine_mod.Machine.init(std.testing.allocator, &.{}, machine_mod.rdram_4mib);
}

fn putWord(bytes: []u8, word: u64) void {
    std.mem.writeInt(u64, bytes[0..8], word, .big);
}

const fill_color: u64 = 0x37000000F800F800;
const fill_rect: u64 = 0x3602002000000000;
const sync_full: u64 = 0x2900000000000000;

fn writeFixture(m: *machine_mod.Machine) !void {
    putWord(m.rdram[0..8], fill_color);
    putWord(m.rdram[8..16], fill_rect);
    putWord(m.rdram[16..24], sync_full);
    m.rdram[0x100] = 0x5E;
    try m.rdp.writeReg(0x00, 0, m.rdram, &m.rsp.dmem, &m.mi);
    try m.rdp.writeReg(0x04, 24, m.rdram, &m.rsp.dmem, &m.mi);
}

test "the fixture trace matches and a second run matches" {
    const first = try traced();
    const second = try traced();
    try std.testing.expectEqualSlices(u6, &.{ 0x37, 0x36, 0x29 }, &first);
    try std.testing.expectEqualSlices(u6, &first, &second);
}

fn traced() ![3]u6 {
    var m = try fresh();
    defer m.deinit();
    try writeFixture(&m);
    try std.testing.expectEqual(@as(usize, 3), m.rdp.commands.items.len);
    try std.testing.expectEqual(@as(u32, 24), m.rdp.current);
    try std.testing.expectEqual(@as(u32, 0xF800F800), @as(u32, @truncate(m.rdp.words.items[0])));
    try std.testing.expectEqual(@as(u12, 0), corner(m.rdp.words.items[1], 12));
    try std.testing.expectEqual(@as(u12, 0), corner(m.rdp.words.items[1], 0));
    try std.testing.expectEqual(@as(u12, 0x20), corner(m.rdp.words.items[1], 44));
    try std.testing.expectEqual(@as(u12, 0x20), corner(m.rdp.words.items[1], 32));
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit != 0);
    try std.testing.expect(m.rdp.status() & (1 << 5) == 0);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x100]);
    try std.testing.expectEqual(@as(u8, 0), m.rdram[0x1000]);
    var ops: [3]u6 = undefined;
    for (m.rdp.commands.items, 0..) |command, index| ops[index] = command.op;
    return ops;
}

test "a short command and an out-of-range list add nothing" {
    var m = try fresh();
    defer m.deinit();
    putWord(m.rdram[0..8], 0x0800000000000000);
    try m.rdp.writeReg(0x00, 0, m.rdram, &m.rsp.dmem, &m.mi);
    try std.testing.expectError(error.Short, m.rdp.writeReg(0x04, 8, m.rdram, &m.rsp.dmem, &m.mi));
    try std.testing.expectEqual(@as(usize, 0), m.rdp.commands.items.len);
    try std.testing.expectEqual(@as(u32, 0), m.rdp.current);
    try std.testing.expectEqual(@as(u32, 0), m.rdp.end);

    var far = try fresh();
    defer far.deinit();
    try far.rdp.writeReg(0x00, 0x400000, far.rdram, &far.rsp.dmem, &far.mi);
    try std.testing.expectError(error.Range, far.rdp.writeReg(0x04, 0x400008, far.rdram, &far.rsp.dmem, &far.mi));
    try std.testing.expectEqual(@as(usize, 0), far.rdp.commands.items.len);

    var stopped = try fresh();
    defer stopped.deinit();
    putWord(stopped.rdram[0..8], 0x0800000000000000);
    try std.testing.expect(stopped.write(.physical, port_base, .word, 0) == null);
    const fault = stopped.write(.physical, port_base + 0x04, .word, 8);
    try std.testing.expect(fault != null and fault.?.kind == .denied);
    try std.testing.expect(stopped.cpu.stopped);
    try std.testing.expectEqual(@as(usize, 0), stopped.rdp.commands.items.len);
}

test "data memory, freeze, and the display interrupt" {
    var m = try fresh();
    defer m.deinit();
    putWord(m.rsp.dmem[0..8], sync_full);
    try m.rdp.writeReg(0x0C, 1 << 1, m.rdram, &m.rsp.dmem, &m.mi);
    try m.rdp.writeReg(0x00, 0, m.rdram, &m.rsp.dmem, &m.mi);
    try m.rdp.writeReg(0x04, 8, m.rdram, &m.rsp.dmem, &m.mi);
    try std.testing.expectEqual(@as(u6, 0x29), m.rdp.commands.items[0].op);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit != 0);
    try std.testing.expect(m.mi.write(0x00, 1 << 11));
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit == 0);
    try std.testing.expectEqual(@as(u32, 1 << 11), m.mi.mode);

    var held = try fresh();
    defer held.deinit();
    putWord(held.rdram[0..8], fill_color);
    try held.rdp.writeReg(0x0C, 1 << 3, held.rdram, &held.rsp.dmem, &held.mi);
    try held.rdp.writeReg(0x00, 0, held.rdram, &held.rsp.dmem, &held.mi);
    try held.rdp.writeReg(0x04, 8, held.rdram, &held.rsp.dmem, &held.mi);
    try std.testing.expectEqual(@as(usize, 0), held.rdp.commands.items.len);
    try held.rdp.writeReg(0x0C, 1 << 2, held.rdram, &held.rsp.dmem, &held.mi);
    try std.testing.expectEqual(@as(u6, 0x37), held.rdp.commands.items[0].op);
    try std.testing.expect(!held.rdp.freeze);
}

test "a triangle is traced and the main processor sees the port" {
    var m = try fresh();
    defer m.deinit();
    var word: [32]u8 = .{0} ** 32;
    putWord(word[0..8], 0x0800000000000000);
    @memcpy(m.rdram[0x40..0x60], &word);
    m.rdram[0x80] = 0x11;
    try std.testing.expect(m.write(.physical, port_base + 0x20, .word, 0x40) == null);
    try std.testing.expect(m.write(.physical, port_base + 0x04, .word, 0x60) == null);
    switch (m.read(.physical, port_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0x40), value),
        .fault => return error.TestUnexpectedResult,
    }
    try std.testing.expectEqual(@as(usize, 1), m.rdp.commands.items.len);
    try std.testing.expectEqual(@as(u6, 0x08), m.rdp.commands.items[0].op);
    try std.testing.expectEqual(@as(u32, 4), m.rdp.commands.items[0].len);
    try std.testing.expectEqual(@as(u8, 0x11), m.rdram[0x80]);
    try std.testing.expectEqual(@as(u32, 0), m.rdp.readReg(0x10));
    try std.testing.expect(m.write(.physical, span_base, .word, 0xAB) == null);
    switch (m.read(.physical, span_base, .word)) {
        .value => |value| try std.testing.expectEqual(@as(u64, 0xAB), value),
        .fault => return error.TestUnexpectedResult,
    }
    const missed = m.read(.physical, span_base + 0x10, .word);
    try std.testing.expect(missed == .fault and missed.fault.kind == .unmapped);
    switch (m.read(.physical, 0x04900000, .word)) {
        .fault => |fault| try std.testing.expectEqual(fault.kind, .unmapped),
        .value => return error.TestUnexpectedResult,
    }

    var through = try fresh();
    defer through.deinit();
    putWord(through.rdram[0..8], sync_full);
    through.rsp.dpc = &through.rdp;
    through.rsp.r[2] = 8;
    // mtc0 r0, c8; mtc0 r2, c9
    const program = [_]u32{ 0x40804000, 0x40824800 };
    std.mem.writeInt(u32, through.rsp.imem[0..4], program[0], .big);
    std.mem.writeInt(u32, through.rsp.imem[4..8], program[1], .big);
    through.rsp.halted = false;
    try std.testing.expectEqual(@as(u32, 2), through.rsp.run(through.rdram, &through.mi, 2));
    try std.testing.expectEqual(@as(u6, 0x29), through.rdp.commands.items[0].op);
    try std.testing.expect(!through.rsp.stopped);
}

fn runList(m: *machine_mod.Machine, at: u32, words: []const u64) !void {
    for (words, 0..) |word, index| {
        const off = at + @as(u32, @intCast(index * 8));
        std.mem.writeInt(u64, m.rdram[off..][0..8], word, .big);
    }
    const end = at + @as(u32, @intCast(words.len * 8));
    try m.rdp.writeReg(0x00, at, m.rdram, &m.rsp.dmem, &m.mi);
    try m.rdp.writeReg(0x04, end, m.rdram, &m.rsp.dmem, &m.mi);
}

fn show(m: *machine_mod.Machine, origin: u32, width: u32, height: u32, wide: bool, out: []vi_mod.Rgba) !void {
    m.vi.control = if (wide) 3 else 2;
    m.vi.origin = origin;
    m.vi.width = width;
    m.vi.vrange = height * 2;
    try std.testing.expectEqual(width * height, try m.vi.present(m.rdram, out));
}

fn expectPixel(pixel: vi_mod.Rgba, r: u8, g: u8, b: u8, a: u8) !void {
    try std.testing.expectEqual(r, pixel.r);
    try std.testing.expectEqual(g, pixel.g);
    try std.testing.expectEqual(b, pixel.b);
    try std.testing.expectEqual(a, pixel.a);
}

const red_fill = [_]u64{
    0x2F30000000000000,
    0x2D0000000001C020,
    0x3F10000700001000,
    0x37000000F800F800,
    0x3601C01C00000000,
};

test "a fill rectangle is presented" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1080] = 0x5E;
    try runList(&m, 0, &red_fill);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1080]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.count);

    var again = try fresh();
    defer again.deinit();
    try runList(&again, 0, &red_fill);
    var second: [64]vi_mod.Rgba = undefined;
    try show(&again, 0x1000, 8, 8, false, &second);
    for (pixels, second) |left, right| {
        try expectPixel(right, left.r, left.g, left.b, left.a);
    }

    var stripe = try fresh();
    defer stripe.deinit();
    try runList(&stripe, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F80007C0,
        0x3601C01C00000000,
    });
    var striped: [64]vi_mod.Rgba = undefined;
    try show(&stripe, 0x1000, 8, 8, false, &striped);
    try expectPixel(striped[0], 255, 0, 0, 0);
    try expectPixel(striped[1], 0, 255, 0, 0);

    var wide = try fresh();
    defer wide.deinit();
    try runList(&wide, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F18000700001000,
        0x37000000FF0000FF,
        0x3601C01C00000000,
    });
    var rgba: [64]vi_mod.Rgba = undefined;
    try show(&wide, 0x1000, 8, 8, true, &rgba);
    for (rgba) |pixel| try expectPixel(pixel, 255, 0, 0, 255);

    var fraction = try fresh();
    defer fraction.deinit();
    try runList(&fraction, 0, &.{
        0x2F30000000000000,
        0x2D00000000020004,
        0x3F10000F00001000,
        0x37000000F800F800,
        0x3601D00000003000,
    });
    var row: [16]vi_mod.Rgba = undefined;
    try show(&fraction, 0x1000, 16, 1, false, &row);
    try expectPixel(row[8], 255, 0, 0, 0);
    try expectPixel(row[9], 0, 0, 0, 0);

    var clipped = try fresh();
    defer clipped.deinit();
    try runList(&clipped, 0, &.{
        0x2F30000000000000,
        0x2D0100000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C01C00000000,
    });
    var clip: [8]vi_mod.Rgba = undefined;
    try show(&clipped, 0x1000, 8, 1, false, &clip);
    try expectPixel(clip[3], 0, 0, 0, 0);
    try expectPixel(clip[4], 255, 0, 0, 0);

    var lower = try fresh();
    defer lower.deinit();
    try runList(&lower, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C008,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C00400000004,
    });
    var rows: [16]vi_mod.Rgba = undefined;
    try show(&lower, 0x1000, 8, 2, false, &rows);
    try expectPixel(rows[0], 0, 0, 0, 0);
    try expectPixel(rows[8], 255, 0, 0, 0);

    var textured = try fresh();
    defer textured.deinit();
    try runList(&textured, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x2401C01C00000000,
        0,
    });
    var from_tex: [64]vi_mod.Rgba = undefined;
    try show(&textured, 0x1000, 8, 8, false, &from_tex);
    for (from_tex) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
}

test "a copy rectangle is presented" {
    var m = try fresh();
    defer m.deinit();
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, m.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&m, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000003000,
        0x2400C00000000000,
        0x0000000010000400,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);
    try expectPixel(row[2], 0, 0, 255, 0);
    try expectPixel(row[3], 255, 255, 255, 255);
    try expectPixel(row[4], 0, 0, 0, 0);

    const block = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    var square_run = try fresh();
    defer square_run.deinit();
    for (block, 0..) |texel, index| {
        const row_at: usize = if (index < 2) 0 else 1;
        const col: usize = index % 2;
        std.mem.writeInt(u16, square_run.rdram[0x800 + row_at * 4 + col * 2 ..][0..2], texel, .big);
    }
    try runList(&square_run, 0, &.{
        0x2F20000000000000,
        0x2D00000000004008,
        0x3F10000100001000,
        0x3D10000100000800,
        0x3510020000000000,
        0x3400000000004004,
        0x2400400400000000,
        0x0000000010000400,
    });
    var square: [4]vi_mod.Rgba = undefined;
    try show(&square_run, 0x1000, 2, 2, false, &square);
    try expectPixel(square[0], 255, 0, 0, 0);
    try expectPixel(square[1], 0, 255, 0, 0);
    try expectPixel(square[2], 0, 0, 255, 0);
    try expectPixel(square[3], 255, 255, 255, 255);

    var flipped = try fresh();
    defer flipped.deinit();
    @memcpy(flipped.rdram[0x800..0x808], square_run.rdram[0x800..0x808]);
    try runList(&flipped, 0, &.{
        0x2F20000000000000,
        0x2D00000000004008,
        0x3F10000100001000,
        0x3D10000100000800,
        0x3510020000000000,
        0x3400000000004004,
        0x2500400400000000,
        0x0000000010000400,
    });
    var exchanged: [4]vi_mod.Rgba = undefined;
    try show(&flipped, 0x1000, 2, 2, false, &exchanged);
    try expectPixel(exchanged[0], 255, 0, 0, 0);
    try expectPixel(exchanged[1], 0, 0, 255, 0);
    try expectPixel(exchanged[2], 0, 255, 0, 0);
    try expectPixel(exchanged[3], 255, 255, 255, 255);
}

test "a refused rectangle writes nothing and stops" {
    var kept = try fresh();
    defer kept.deinit();
    var triangle = [_]u64{0} ** 9;
    triangle[0] = 0x0800000000000000;
    triangle[4] = 0x2F30000000000000;
    triangle[5] = 0x2D0000000001C020;
    triangle[6] = 0x3F10000700001000;
    triangle[7] = 0x37000000F800F800;
    triangle[8] = 0x3601C01C00000000;
    try runList(&kept, 0, &triangle);
    var painted: [64]vi_mod.Rgba = undefined;
    try show(&kept, 0x1000, 8, 8, false, &painted);
    try expectPixel(painted[0], 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u6, 0x08), kept.rdp.commands.items[0].op);

    var cycle = try fresh();
    defer cycle.deinit();
    try runList(&cycle, 0, &.{
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C01C00000000,
    });
    try std.testing.expectEqual(@as(u8, 0), cycle.rdram[0x1000]);

    var copied = try fresh();
    defer copied.deinit();
    try std.testing.expectError(error.Refused, runList(&copied, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C01C00000000,
    }));
    try std.testing.expectEqual(@as(u8, 0), copied.rdram[0x1000]);

    var outside = try fresh();
    defer outside.deinit();
    try std.testing.expectError(error.Refused, runList(&outside, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F10000700400000,
        0x37000000F800F800,
        0x3601C01C00000000,
    }));
    try std.testing.expectEqual(@as(u8, 0), outside.rdram[0x1000]);
    const fault = outside.write(.physical, port_base + 4, .word, 40);
    try std.testing.expect(fault != null and fault.?.kind == .denied);
    try std.testing.expect(outside.cpu.stopped);

    var wide_copy = try fresh();
    defer wide_copy.deinit();
    try std.testing.expectError(error.Refused, runList(&wide_copy, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000003000,
        0x2400C00000000000,
        0x0000000010000400,
    }));
    try std.testing.expectEqual(@as(u8, 0), wide_copy.rdram[0x1000]);

    var overrun = try fresh();
    defer overrun.deinit();
    try std.testing.expectError(error.Refused, runList(&overrun, 0, &.{
        0x3D10000300000800,
        0x351003FF00000000,
        0x3300000000007000,
    }));
    try std.testing.expectEqual(@as(u8, 0), overrun.rdp.tmem[4088]);
}
