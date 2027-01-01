//! RDP command port. A list becomes a trace. Fill, copy, and primitive rectangles paint.
//! Mode bit 6 blends the primitive color with the stored pixel at half.
//! A one-cycle textured triangle paints nearest 16-bit texels. A smaller 16-bit depth wins.
//! A one-cycle texture rectangle replaces the pixel with the nearest 16-bit texel.
//! Clamp with mask 0 repeats the edge texel.
//! A flat or horizontally sloped shade paints a triangle. Intensity and color-index texels expand.
//! Environment color and one channel multiply are selected by the combiner word.
//! Intensity-alpha and one 32-bit texel paint. YUV writes nothing. Fog, blend, key, and convert are stored.

const std = @import("std");
const coverage_mod = @import("../video/coverage.zig");
const mi_mod = @import("../bus/mi.zig");
const machine_mod = @import("../machine/machine.zig");
const vi_mod = @import("../video/vi.zig");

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
    sl: u12 = 0,
    tl: u12 = 0,
    sh: u12 = 0,
    th: u12 = 0,
    /// Set when Load Block placed this tile. Odd rows are stored with their 32-bit halves exchanged.
    block: bool = false,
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
    /// RDP cycle counter. Boot ucode reads it through SP COP0; a stuck zero makes that path DMA onto the exception vectors.
    clock: u32 = 0,
    /// Set while the RSP is writing this register. A full sync then waits for the task-done break, so the main processor sees the signal and the display interrupt together.
    hold_dp: bool = false,
    dp_late: bool = false,
    commands: std.ArrayList(Command) = .empty,
    words: std.ArrayList(u64) = .empty,
    span: [4]u32 = .{ 0, 0, 0, 0 },
    color_set: bool = false,
    color_format: u3 = 0,
    color_size: u2 = 0,
    color_width: u32 = 1,
    color_addr: u32 = 0,
    fill_color: u32 = 0,
    prim_set: bool = false,
    prim_r: u8 = 0,
    prim_g: u8 = 0,
    prim_b: u8 = 0,
    prim_a: u8 = 0,
    prim_lod: u8 = 0,
    prim_z: u16 = 0,
    env_set: bool = false,
    env_r: u8 = 0,
    env_g: u8 = 0,
    env_b: u8 = 0,
    env_a: u8 = 0,
    fog_r: u8 = 0,
    fog_g: u8 = 0,
    fog_b: u8 = 0,
    blend_r: u8 = 0,
    blend_g: u8 = 0,
    blend_b: u8 = 0,
    key_gb: u64 = 0,
    key_r: u64 = 0,
    convert: u64 = 0,
    combine_set: bool = false,
    combine: u64 = 0,
    tlut_len: u32 = 0,
    z_set: bool = false,
    z_size: u2 = 0,
    z_width: u32 = 1,
    z_addr: u32 = 0,
    /// gsDPSetDepthImage carries only an address. The buffer is 16-bit and matches the color image width.
    z_follow_color: bool = false,
    scissor_ulx: u12 = 0,
    scissor_uly: u12 = 0,
    scissor_lrx: u12 = 0,
    scissor_lry: u12 = 0,
    modes: u64 = 0,
    tiles: [8]Tile = @splat(.{}),
    tex_set: bool = false,
    tex_format: u3 = 0,
    tex_size: u2 = 0,
    tex_width: u32 = 1,
    tex_addr: u32 = 0,
    tmem: [4096]u8 = @splat(0),
    /// One entry per 16-bit word of memory, see `coverage.zig`. Empty until a triangle asks for smooth edges.
    coverage: []u8 = &.{},

    pub fn deinit(self: *Rdp) void {
        self.allocator.free(self.coverage);
        self.coverage = &.{};
        self.commands.deinit(self.allocator);
        self.words.deinit(self.allocator);
        self.commands = .empty;
        self.words = .empty;
    }

    pub fn readReg(self: *Rdp, offset: u32) u32 {
        return switch (offset) {
            0x00 => self.start,
            0x04 => self.end,
            0x08 => self.current,
            0x0C => self.status(),
            0x10 => blk: {
                self.clock +%= 1;
                break :blk self.clock;
            },
            0x14 => if (self.pipe_busy) 0xFFFFFF else 0,
            0x18 => if (self.pipe_busy) 0xFFFFFF else 0,
            0x1C => 0,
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

    fn noteSync(self: *Rdp, mi: *mi_mod.Mi) void {
        if (self.hold_dp) {
            self.dp_late = true;
            return;
        }
        mi.pending |= mi_mod.Mi.dp_bit;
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
        // The pointer can move backward when the buffer wraps. That write stores the new end and does not fault the processor.
        if (requested < from) {
            self.end = requested;
            return;
        }
        const accepted = try self.preflight(from, requested, rdram, dmem);
        // The trace is only the list just run. Keeping every list allocates until the machine stops.
        self.commands.clearRetainingCapacity();
        self.words.clearRetainingCapacity();
        self.end = requested;
        // A refused command paints nothing for itself and is still consumed. Leaving current behind
        // makes the signal processor send the same list again.
        try self.commit(from, accepted, rdram, dmem, mi);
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
        if (self.end < from) {
            self.current = self.end;
            self.start_pending = false;
            return;
        }
        const accepted = try self.preflight(from, self.end, rdram, dmem);
        const done = self.end;
        try self.commit(from, accepted, rdram, dmem, mi);
        self.current = done;
        self.start_pending = false;
    }

    fn preflight(self: *const Rdp, from: u32, to: u32, rdram: []const u8, dmem: []const u8) Error!u32 {
        var at = from;
        while (at < to) {
            if (to - at < 8) return if (at == from) error.Short else at;
            const first = self.wordAt(at, rdram, dmem) catch |err| return if (at == from) err else at;
            const nbytes = wordsOf(@truncate(first >> 56)) * 8;
            if (to - at < nbytes) return if (at == from) error.Short else at;
            var step: u32 = 8;
            var ahead = false;
            while (step < nbytes) : (step += 8) {
                _ = self.wordAt(at + step, rdram, dmem) catch |err| {
                    if (at == from) return err;
                    ahead = true;
                    break;
                };
            }
            if (ahead) return at;
            at += nbytes;
        }
        return at;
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
            if (op == 0x26 or op == 0x27 or op == 0x28 or op == 0x29) self.pipe_busy = false else self.pipe_busy = true;
            if (op == 0x29) self.noteSync(mi);
            // A refused command writes none of its own pixels. The list keeps going.
            apply(self, op, self.words.items[origin..][0..len], rdram) catch |err| {
                if (err != error.Refused) return err;
            };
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
        0x00, 0x28 => {},
        0x24, 0x25, 0x36 => try paint(self, op, words, rdram),
        0x2A => self.key_gb = word,
        0x2B => self.key_r = word,
        0x2C => self.convert = word,
        0x2D => {
            self.scissor_ulx = corner(word, 44);
            self.scissor_uly = corner(word, 32);
            self.scissor_lrx = corner(word, 12);
            self.scissor_lry = corner(word, 0);
        },
        0x2F => self.modes = word,
        0x32 => storeTileSize(self, word),
        0x33 => try loadBlock(self, word, rdram),
        0x34 => try loadTile(self, word, rdram),
        0x30 => try loadTlut(self, word, rdram),
        0x35 => storeTile(self, word),
        0x2E => self.prim_z = @truncate(word >> 16),
        0x37 => self.fill_color = @truncate(word),
        0x38 => storeRgb(word, &self.fog_r, &self.fog_g, &self.fog_b),
        0x39 => storeRgb(word, &self.blend_r, &self.blend_g, &self.blend_b),
        0x3A => {
            self.prim_set = true;
            self.prim_lod = @truncate(word >> 40);
            self.prim_r = @truncate(word >> 24);
            self.prim_g = @truncate(word >> 16);
            self.prim_b = @truncate(word >> 8);
            self.prim_a = @truncate(word);
        },
        0x3B => {
            self.env_set = true;
            self.env_r = @truncate(word >> 24);
            self.env_g = @truncate(word >> 16);
            self.env_b = @truncate(word >> 8);
            self.env_a = @truncate(word);
        },
        0x3C => {
            self.combine_set = true;
            self.combine = word;
        },
        0x3D => {
            storeTexture(self, word);
        },
        0x3E => storeDepth(self, word),
        0x3F => storeColor(self, word),
        else => {},
    }
}

fn storeRgb(word: u64, r: *u8, g: *u8, b: *u8) void {
    r.* = @truncate(word >> 16);
    g.* = @truncate(word >> 8);
    b.* = @truncate(word);
}

fn storeDepth(self: *Rdp, word: u64) void {
    self.z_set = true;
    const siz: u2 = @truncate(word >> 51);
    const span = @as(u32, @truncate(word >> 32)) & 0x3FF;
    // The depth-image command in the display list is only an address. Size and width are zero; the buffer is 16-bit and as wide as the color image.
    if (siz == 0 and span == 0) {
        self.z_size = 2;
        self.z_width = if (self.color_width == 0) 1 else self.color_width;
        self.z_follow_color = true;
    } else {
        self.z_size = siz;
        self.z_width = span + 1;
        self.z_follow_color = false;
    }
    self.z_addr = @as(u32, @truncate(word)) & 0xFFFFFF;
}

fn storeColor(self: *Rdp, word: u64) void {
    self.color_set = true;
    self.color_format = @truncate(word >> 53);
    self.color_size = @truncate(word >> 51);
    self.color_width = (@as(u32, @truncate(word >> 32)) & 0x3FF) + 1;
    self.color_addr = @as(u32, @truncate(word)) & 0xFFFFFF;
    if (self.z_follow_color) self.z_width = self.color_width;
}

fn storeTexture(self: *Rdp, word: u64) void {
    self.tex_set = true;
    self.tex_format = @truncate(word >> 53);
    self.tex_size = @truncate(word >> 51);
    self.tex_width = (@as(u32, @truncate(word >> 32)) & 0x3FF) + 1;
    self.tex_addr = @as(u32, @truncate(word)) & 0xFFFFFF;
}

fn storeTileSize(self: *Rdp, word: u64) void {
    const index: u3 = @truncate(word >> 24);
    self.tiles[index].sl = @truncate(word >> 44);
    self.tiles[index].tl = @truncate(word >> 32);
    self.tiles[index].sh = @truncate(word >> 12);
    self.tiles[index].th = @truncate(word);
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

fn shadeChan(base: u32, dx: u32, x: i32) Error!u8 {
    const sum = @as(i64, @as(i32, @bitCast(base))) + @as(i64, @as(i32, @bitCast(dx))) * x;
    if (sum & 0xFFFF != 0) return error.Refused;
    const whole = sum >> 16;
    if (whole < 0 or whole > 255) return error.Refused;
    return @intCast(whole);
}

fn paintShade(self: *Rdp, words: []const u64, rdram: []u8) Error!void {
    const op: u6 = @truncate(words[0] >> 56);
    const cycle: u2 = @truncate(self.modes >> 52);
    if (cycle != 0 or op & 2 != 0 or op & 1 != 0) {
        return;
    }
    if (!self.color_set) return;
    if (self.color_format != 0 or self.color_size != 2) {
        return error.Refused;
    }
    if (((self.modes >> 51) & 1) == 1 or ((self.modes >> 47) & 1) == 1 or (self.modes & 1) == 1) {
        return error.Refused;
    }
    if (words.len < 12) return error.Short;
    if (words[8] != 0 or words[9] != 0 or words[10] != 0 or words[11] != 0) {
        return error.Refused;
    }
    const drdx: u32 = @truncate(words[6] >> 32);
    if (@as(u32, @truncate(words[6])) != 0 or words[7] != 0) {
        return error.Refused;
    }
    const header = words[0];
    const yh = fixed14(header, 32);
    const ym = fixed14(header, 16);
    const yl = fixed14(header, 0);
    const xh = fixed16(words[2], true);
    const xm = fixed16(words[3], true);
    const xl = fixed16(words[1], true);
    const dxh = fixed16(words[2], false);
    const dxm = fixed16(words[3], false);
    const dxl = fixed16(words[1], false);
    if ((yh | ym | yl) & 3 != 0) {
        return error.Refused;
    }
    if ((xh | xm | xl | dxh | dxm | dxl) & 0xFFFF != 0) {
        return error.Refused;
    }
    const y0 = yh >> 2;
    const y1 = yl >> 2;
    const ym_px = ym >> 2;
    const xh_left = (header >> 55) & 1 == 1;
    const Px = struct { x: i32, y: i32, r: u8, g: u8, b: u8, a: u8 };
    var painted: [64]Px = undefined;
    var count: usize = 0;
    var y = y0;
    var walk_xh = xh;
    var walk_xm = xm;
    var walk_xl = xl;
    while (y < y1) : (y += 1) {
        const major = walk_xh >> 16;
        const minor = if (y < ym_px) walk_xm >> 16 else walk_xl >> 16;
        const left = if (xh_left) major else minor;
        const right = if (xh_left) minor else major;
        var x = left;
        while (x < right) : (x += 1) {
            if (!inside(self, x, y)) continue;
            if (count == painted.len) {
                return error.Refused;
            }
            if (dest(self, x, y, 2, rdram.len) == null) {
                return error.Refused;
            }
            painted[count] = .{
                .x = x,
                .y = y,
                .r = try shadeChan(@truncate(words[4] >> 32), drdx, x - left),
                .g = try shadeChan(@truncate(words[4]), 0, 0),
                .b = try shadeChan(@truncate(words[5] >> 32), 0, 0),
                .a = try shadeChan(@truncate(words[5]), 0, 0),
            };
            count += 1;
        }
        walk_xh += dxh;
        walk_xm += dxm;
        walk_xl += dxl;
    }
    for (painted[0..count]) |px| {
        if (!nearer(self, px.x, px.y, rdram)) continue;
        const at = dest(self, px.x, px.y, 2, rdram.len).?;
        var color_word = pack555(px.r, px.g, px.b);
        if (px.a != 0) color_word |= 1;
        std.mem.writeInt(u16, rdram[at..][0..2], color_word, .big);
    }
}

/// A triangle that carries depth uses the machine's edge order: the top is the low half of the word and the bottom is the high half. The lower edge starts at the middle vertex. Texture coordinates are s10.21 and are divided by w.
fn paintGame(self: *Rdp, op: u6, words: []const u64, rdram: []u8) void {
    if (!self.color_set or self.color_format != 0 or self.color_size != 2) return;
    if (words.len < 4) return;
    const header = words[0];
    const yl = fixed14(header, 32);
    const ym = fixed14(header, 16);
    const yh = fixed14(header, 0);
    const xh = fixed16(words[2], true);
    const xm = fixed16(words[3], true);
    const xl = fixed16(words[1], true);
    const dxh = fixed16(words[2], false);
    const dxm = fixed16(words[3], false);
    const dxl = fixed16(words[1], false);
    const y0 = yh >> 2;
    // The bottom edge belongs to this triangle when it falls inside the scanline. Dropping that row opens a line across the mesh.
    const y1 = if ((yl & 3) != 0) (yl >> 2) + 1 else (yl >> 2);
    const clip_top = edge(self.scissor_uly, false);
    const clip_bot = edge(self.scissor_lry, true);
    const clip_left = edge(self.scissor_ulx, false);
    const clip_right = edge(self.scissor_lrx, true);
    // A triangle that starts above the scissor is still visible. Dropping it on height leaves holes.
    if (y0 >= y1 or y1 <= clip_top or y0 >= clip_bot) return;
    const ym_px = ym >> 2;
    const xh_left = (header >> 55) & 1 == 1;
    const tile = self.tiles[@as(u3, @truncate(header >> 48))];
    const textured = op & 2 != 0;
    const shaded = op & 4 != 0;
    const tex_at: usize = if (shaded) 12 else 4;
    var s_edge: i64 = 0;
    var t_edge: i64 = 0;
    var w_edge: i64 = 1 << 21;
    var dsdx: i64 = 0;
    var dtdx: i64 = 0;
    var dwdx: i64 = 0;
    var dsde: i64 = 0;
    var dtde: i64 = 0;
    var dwde: i64 = 0;
    if (textured and words.len >= tex_at + 8) {
        const tex = words[tex_at..];
        s_edge = coeff32(tex[0], 48, tex[2], 48);
        t_edge = coeff32(tex[0], 32, tex[2], 32);
        w_edge = coeff32(tex[0], 16, tex[2], 16);
        dsdx = coeff32(tex[1], 48, tex[3], 48);
        dtdx = coeff32(tex[1], 32, tex[3], 32);
        dwdx = coeff32(tex[1], 16, tex[3], 16);
        dsde = coeff32(tex[4], 48, tex[6], 48);
        dtde = coeff32(tex[4], 32, tex[6], 32);
        dwde = coeff32(tex[4], 16, tex[6], 16);
    }
    var r_edge: i64 = 0;
    var g_edge: i64 = 0;
    var b_edge: i64 = 0;
    var a_edge: i64 = 0;
    var drdx: i64 = 0;
    var dgdx: i64 = 0;
    var dbdx: i64 = 0;
    var dadx: i64 = 0;
    var drde: i64 = 0;
    var dgde: i64 = 0;
    var dbde: i64 = 0;
    var dade: i64 = 0;
    if (shaded and words.len >= 12) {
        const shade = words[4..12];
        r_edge = coeff32(shade[0], 48, shade[2], 48);
        g_edge = coeff32(shade[0], 32, shade[2], 32);
        b_edge = coeff32(shade[0], 16, shade[2], 16);
        a_edge = coeff32(shade[0], 0, shade[2], 0);
        drdx = coeff32(shade[1], 48, shade[3], 48);
        dgdx = coeff32(shade[1], 32, shade[3], 32);
        dbdx = coeff32(shade[1], 16, shade[3], 16);
        dadx = coeff32(shade[1], 0, shade[3], 0);
        drde = coeff32(shade[4], 48, shade[6], 48);
        dgde = coeff32(shade[4], 32, shade[6], 32);
        dbde = coeff32(shade[4], 16, shade[6], 16);
        dade = coeff32(shade[4], 0, shade[6], 0);
    }
    var z_at: usize = 4;
    if (shaded) z_at += 8;
    if (textured) z_at += 8;
    var z_edge: i64 = 0;
    var dzdx: i64 = 0;
    var dzde: i64 = 0;
    const z_on = words.len >= z_at + 2 and self.z_set and self.z_size == 2;
    if (z_on) {
        z_edge = @as(i64, @as(i32, @bitCast(@as(u32, @truncate(words[z_at] >> 32)))));
        dzdx = @as(i64, @as(i32, @bitCast(@as(u32, @truncate(words[z_at])))));
        dzde = @as(i64, @as(i32, @bitCast(@as(u32, @truncate(words[z_at + 1] >> 32)))));
    }
    const compare_z = z_on and (self.modes & (1 << 4)) != 0;
    const write_z = z_on and (self.modes & (1 << 5)) != 0;
    // Paper Mario speech bubbles enable G_TP_PERSP on orthographic CI4 quads. With the
    // non-perspective coefficient layout that path produces (s<<10)/w ≈ texel*1024, so the
    // 8-wide mid tile wraps every pixel into vertical multicolour noise. Skip the divide for
    // CI4 without a Z compare; 3D colour-index meshes keep perspective.
    const want_persp = (self.modes & (@as(u64, 1) << 51)) != 0;
    const persp = want_persp and (compare_z or tile.format != 2 or tile.size != 0);
    var combiner = Combiner.of(self);
    if (!shaded) combiner.setShade(wideOf(primRgb(self)));
    const next_tile = self.tiles[@as(u3, @truncate(header >> 48)) +% 1];
    const near = Sampler.of(tile);
    const far = Sampler.of(next_tile);
    const band = dzBand(dzdx, dzde);
    const zmode: u2 = @truncate(self.modes >> 10);
    const filt: u2 = @truncate(self.modes >> 44);
    const two = combiner.two;
    const filtered = filt >= 2 or two;
    const over = blends(self.modes);
    const drops_clear = rejectsClear(self.modes, 0, textured and tile.format != 4);
    const smooth: ?Smooth = if (self.modes & Smooth.enable != 0 and coveragePlane(self, rdram.len)) Smooth.of(self.modes, over, drops_clear) else null;
    const shade_dx: Four = .{ drdx, dgdx, dbdx, dadx };
    // s, t, w, and depth.
    const place_dx: Four = .{ dsdx, dtdx, dwdx, dzdx };
    var y: i32 = y0;
    // XH, XM, and the attributes are stored at the top of the scanline that contains yh, even when yh is fractional. Only XL is stored at the fractional ym.
    // Moving the first two by the fraction throws a nearly flat edge far outside the triangle.
    var walk_xh: i64 = xh;
    var walk_xm: i64 = xm;
    var walk_xl: i64 = pull(xl, dxl, ym & 3);
    // Coefficients are valid at the integer yh. Jump the hidden rows above the scissor in one step.
    if (y < clip_top) {
        const mid: i32 = if (ym_px < clip_top) ym_px else clip_top;
        if (y < mid) {
            const skip: i64 = @intCast(mid - y);
            walk_xh += skip * dxh;
            walk_xm += skip * dxm;
            s_edge += skip * dsde;
            t_edge += skip * dtde;
            w_edge += skip * dwde;
            r_edge += skip * drde;
            g_edge += skip * dgde;
            b_edge += skip * dbde;
            a_edge += skip * dade;
            z_edge += skip * dzde;
            y = mid;
        }
        if (y < clip_top) {
            const skip: i64 = @intCast(clip_top - y);
            walk_xh += skip * dxh;
            walk_xl += skip * dxl;
            s_edge += skip * dsde;
            t_edge += skip * dtde;
            w_edge += skip * dwde;
            r_edge += skip * drde;
            g_edge += skip * dgde;
            b_edge += skip * dbde;
            a_edge += skip * dade;
            z_edge += skip * dzde;
            y = clip_top;
        }
    }
    const y_end: i32 = if (y1 < clip_bot) y1 else clip_bot;
    while (y < y_end) : (y += 1) {
        // A scanline is four subpixels. Only the ones between yh and yl belong to this triangle.
        const row = y * 4;
        var k0: i32 = 0;
        while (k0 < 4 and row + k0 < yh) k0 += 1;
        var k1: i32 = 3;
        while (k1 >= k0 and row + k1 >= yl) k1 -= 1;
        if (k0 <= k1) {
            const major0 = atSub(walk_xh, dxh, k0);
            const minor0 = if (row + k0 < ym) atSub(walk_xm, dxm, k0) else atSub(walk_xl, dxl, k0);
            const left0 = if (xh_left) major0 else minor0;
            const right0 = if (xh_left) minor0 else major0;
            // The outermost ends across those subpixels. A nearly horizontal edge crosses many pixels on one row; keeping only one of them opens a gap along the silhouette.
            // A subpixel whose edges have crossed covers nothing, and the middle vertex can be the widest point.
            var left_far: i64 = std.math.maxInt(i64);
            var right_far: i64 = std.math.minInt(i64);
            // Where the edges sit on the subpixels that reach furthest left and furthest right.
            var left_reach: Reach = .{};
            var right_reach: Reach = .{};
            var rows = coverage_mod.Rows{};
            var reaches: [4]Reach = undefined;
            var reach_count: usize = 0;
            var k = k0;
            while (k <= k1) : (k += 1) {
                const major = atSub(walk_xh, dxh, k);
                const minor = if (row + k < ym) atSub(walk_xm, dxm, k) else atSub(walk_xl, dxl, k);
                const lo = if (xh_left) major else minor;
                const hi = if (xh_left) minor else major;
                if (lo > hi) continue;
                rows.left[@intCast(k)] = lo;
                rows.right[@intCast(k)] = hi;
                const reach = Reach{ .left = lo, .right = hi, .major = major, .k = k };
                reaches[reach_count] = reach;
                reach_count += 1;
                if (lo < left_far) {
                    left_far = lo;
                    left_reach = reach;
                }
                if (hi > right_far) {
                    right_far = hi;
                    right_reach = reach;
                }
            }
            const left_c = coverFrom(fit32(left0));
            const right_c = coverFrom(fit32(right0));
            const left = spanLo(fit32(left_far));
            const right = spanHi(fit32(right_far));
            const major_w = major0;
            const y_shift: i64 = k0;
            // An inverted span is the far side of the edge. Filling the raw range smears across the screen.
            if (right > left) {
                var x: i32 = if (left > clip_left) left else clip_left;
                // Addresses grow with x, so a row that leaves memory ends at the first pixel outside.
                const row_at = @as(u64, self.color_addr) + @as(u64, @intCast(y)) * self.color_width * 2;
                const room: i32 = @intCast(@min((rdram.len -| row_at) / 2, 0x10000));
                const x_end: i32 = @min(right, clip_right + 1, room);
                const z_row = @as(u64, self.z_addr) + @as(u64, @intCast(y)) * self.z_width * 2;
                const inner_lo = left_c;
                const inner_hi = right_c - 1;
                const depth_lo = spanHi(fit32(left0));
                const depth_hi = spanLo(fit32(right0));
                const shade_base: Four = .{
                    nudge(r_edge, drde, y_shift),
                    nudge(g_edge, dgde, y_shift),
                    nudge(b_edge, dbde, y_shift),
                    nudge(a_edge, dade, y_shift),
                };
                const place_base: Four = .{
                    nudge(s_edge, dsde, y_shift),
                    nudge(t_edge, dtde, y_shift),
                    nudge(w_edge, dwde, y_shift),
                    nudge(z_edge, dzde, y_shift),
                };
                const solid = rows.solid();
                // The values of the previous pixel, when it was inside the inner span.
                var prev_xs: i32 = std.math.minInt(i32);
                var place: Four = @splat(0);
                var tint: Four = @splat(0);
                while (x < x_end) : (x += 1) {
                    var eighths: u32 = 8;
                    if (smooth != null and (x < solid.first or x >= solid.end)) {
                        eighths = rows.eighths(x);
                        if (eighths == 0) continue;
                    }
                    var z: i64 = undefined;
                    if (x < inner_lo or x > inner_hi) {
                        // The first subpixel row does not reach this pixel, so take the values on the row that comes closest.
                        // Repeating the end of the first row smears one texel along a nearly flat edge.
                        const reach = Reach.nearest(reaches[0..reach_count], x);
                        place = reach.values(.{ s_edge, t_edge, w_edge, z_edge }, place_dx, .{ dsde, dtde, dwde, dzde }, x);
                        if (shaded) tint = reach.values(.{ r_edge, g_edge, b_edge, a_edge }, shade_dx, .{ drde, dgde, dbde, dade }, x);
                        prev_xs = std.math.minInt(i32);
                        z = place[3];
                    } else {
                        if (x == prev_xs +% 1) {
                            place +%= place_dx;
                            tint +%= shade_dx;
                        } else {
                            place = alongFour(place_base, place_dx, x, major_w);
                            if (shaded) tint = alongFour(shade_base, shade_dx, x, major_w);
                        }
                        prev_xs = x;
                        // A pixel on the edge can start outside the span. On a steep sliver that small step puts the depth in front of everything, so take it at the closest point inside, on the subpixel that reaches it.
                        z = if (x >= depth_lo and x <= depth_hi)
                            place[3]
                        else
                            (if (x < depth_lo) left_reach else right_reach).depth(z_edge, dzdx, dzde, x);
                    }
                    const depth = depthBits(z);
                    const z_at_pixel = z_row + @as(u64, @intCast(x)) * 2;
                    const z_inside = z_at_pixel + 2 <= rdram.len;
                    var in_front = true;
                    // Near enough to the stored surface to be its neighbor across a shared edge.
                    var touches = true;
                    if (compare_z and z_inside) {
                        const old = std.mem.readInt(u16, rdram[@intCast(z_at_pixel)..][0..2], .big);
                        in_front = depthPasses(zmode, depth, old, band);
                        touches = depth +| band >= old;
                        if (!in_front) {
                            const may_join = if (smooth) |edges| zmode < 2 and (eighths < 8 or edges.from_alpha) else false;
                            if (!may_join or depth > old +| band) continue;
                        }
                    }
                    const w_pix = place[2];
                    if (persp and textured and w_pix <= 0) continue;
                    if (shaded) combiner.setShade(clampFour(tint));
                    if (textured) {
                        // A missed sample is outside the tile. Painting zero there cuts a black line through the picture.
                        var texel: Color = undefined;
                        if (filtered) {
                            const s_pos = projectFixed(place[0], w_pix, persp);
                            const t_pos = projectFixed(place[1], w_pix, persp);
                            texel = near.filter(self, s_pos, t_pos, filt) orelse continue;
                            combiner.setTexel(texel);
                            // Two-cycle TEXEL1 is the next tile. OoT's sky and field blend that tile by primitive or environment alpha.
                            combiner.setTexel1(if (two and combiner.reads_texel1) far.filter(self, s_pos, t_pos, filt) orelse texel else texel);
                        } else {
                            const ss = projectTexel(place[0], w_pix, persp);
                            const tt = projectTexel(place[1], w_pix, persp);
                            texel = wideOf(gameTexel(self, tile, shiftTexel(ss, tile.shift_s), shiftTexel(tt, tile.shift_t)) orelse continue);
                            combiner.setTexel(texel);
                            combiner.setTexel1(texel);
                        }
                    }
                    const color: Color = if (self.combine_set)
                        combiner.mix()
                    else if (textured) (if (shaded) wideOf(modulate(narrowOf(combiner.sources[1]), narrowOf(combiner.sources[4]))) else combiner.sources[1]) else combiner.sources[4];
                    // Bit 0 is the alpha compare. Bit 12 is coverage-from-alpha: a clear texel is not painted, so a sprite keeps the picture behind it.
                    if (drops_clear and color[3] == 0) continue;
                    const at: usize = @intCast(row_at + @as(u64, @intCast(x)) * 2);
                    if (smooth) |edges| {
                        if (!edges.write(color, eighths, in_front, touches, rdram[at..][0..2], &self.coverage[at / 2])) continue;
                    } else {
                        writeColor(color, over, rdram[at..][0..2]);
                        if (self.coverage.len != 0) self.coverage[at / 2] = coverage_mod.whole;
                    }
                    if (write_z and z_inside) std.mem.writeInt(u16, rdram[@intCast(z_at_pixel)..][0..2], depth, .big);
                }
            }
        }
        walk_xh += dxh;
        walk_xm += dxm;
        if (y >= ym_px) walk_xl += dxl;
        s_edge += dsde;
        t_edge += dtde;
        w_edge += dwde;
        r_edge += drde;
        g_edge += dgde;
        b_edge += dbde;
        a_edge += dade;
        z_edge += dzde;
    }
}

/// Four attributes that step together.
const Four = @Vector(4, i64);
/// Red, green, blue, and alpha, 0 to 255.
const Color = @Vector(4, i32);

fn wideOf(c: Rgb) Color {
    return @as(@Vector(4, u8), .{ c.r, c.g, c.b, c.a });
}

fn narrowOf(c: Color) Rgb {
    const bytes: [4]u8 = @as(@Vector(4, u8), @intCast(c));
    return .{ .r = bytes[0], .g = bytes[1], .b = bytes[2], .a = bytes[3] };
}

fn alongFour(base: Four, dedx: Four, x: i32, edge_x: i64) Four {
    return .{
        along(base[0], dedx[0], x, edge_x),
        along(base[1], dedx[1], x, edge_x),
        along(base[2], dedx[2], x, edge_x),
        along(base[3], dedx[3], x, edge_x),
    };
}

/// The whole part of four 16.16 channels, held to 0 through 255.
fn clampFour(value: Four) Color {
    const held = @min(@max(value, @as(Four, @splat(0))), @as(Four, @splat(0xFFFFFF)));
    return @as(Color, @intCast(held)) >> @splat(16);
}

/// True when the blender mixes with the stored pixel. The modes are the ones `blendOver` accepts.
fn blends(modes: u64) bool {
    const xlu = (modes >> 30) & 3 == 0 and (modes >> 26) & 3 == 0 and (modes >> 22) & 3 == 1 and (modes >> 18) & 3 == 0;
    return xlu or (modes & (@as(u64, 1) << 14)) != 0;
}

/// `writeRgb` for a 16-bit pixel.
inline fn writeColor(src: Color, over: bool, pixel: *[2]u8) void {
    var out = src;
    const alpha = src[3];
    if (over and alpha < 255) {
        // The stored pixel shows through whole, so it stays.
        if (alpha == 0) return;
        const Wide = @Vector(4, u16);
        const a: Wide = @splat(@intCast(alpha));
        const dst: Wide = @intCast(spread16(std.mem.readInt(u16, pixel, .big)));
        out = (@as(Wide, @intCast(src)) * a + dst * (@as(Wide, @splat(255)) - a)) / @as(Wide, @splat(255));
    }
    const word: u32 = @bitCast(@as(@Vector(4, u8), @intCast(out)));
    const little = if (native_little) word else @byteSwap(word);
    var stored = (little & 0xF8) << 8 | (little >> 8 & 0xF8) << 3 | (little >> 16 & 0xF8) >> 2;
    if (alpha != 0) stored |= 1;
    std.mem.writeInt(u16, pixel, @intCast(stored), .big);
}

/// The coverage plane follows the size of memory. False when there is no room for it, and edges then stay hard.
fn coveragePlane(self: *Rdp, memory: usize) bool {
    if (self.coverage.len == memory / 2) return true;
    const plane = self.allocator.alloc(u8, memory / 2) catch return false;
    @memset(plane, coverage_mod.whole);
    self.allocator.free(self.coverage);
    self.coverage = plane;
    return true;
}

/// Antialiased writes. A surface joins the one already in the pixel while the two do not fill it, and replaces it otherwise.
/// An outline pixel keeps its full color and its coverage; the video interface mixes it with what surrounds it.
const Smooth = struct {
    /// Mode bit 3.
    const enable: u64 = 1 << 3;

    over: bool,
    /// Bit 6. Without it the stored pixel counts as whole.
    reads: bool,
    /// Bit 7. A translucent surface colors a pixel only once it is full, so a shared edge is not blended twice.
    color_when_full: bool,
    /// Bit 12. The texel alpha scales the coverage.
    from_alpha: bool,
    store: enum(u2) { clamp, wrap, full, save },

    fn of(modes: u64, over: bool, has_alpha: bool) Smooth {
        return .{
            .over = over,
            .reads = modes & (1 << 6) != 0,
            .color_when_full = modes & (1 << 7) != 0,
            .from_alpha = has_alpha and modes & (1 << 12) != 0,
            .store = @enumFromInt(@as(u2, @truncate(modes >> 8))),
        };
    }

    /// False when the pixel stays as it was.
    inline fn write(self: *const Smooth, src: Color, covered_eighths: u32, in_front: bool, touches: bool, pixel: *[2]u8, entry: *u8) bool {
        var eighths = covered_eighths;
        if (self.from_alpha) {
            eighths = (eighths * @as(u32, @intCast(src[3])) + 128) / 255;
            if (eighths == 0) return false;
        }
        const old = std.mem.readInt(u16, pixel, .big);
        const stored = if (self.reads) coverage_mod.of(entry.*, old) else 8;
        const sum = eighths + stored;
        const fills = sum > 8;
        // Two surfaces that overlap compete for the pixel, and only the nearer one wins.
        if (fills and !in_front) return false;
        const joins = self.over or (!fills and touches);
        if (self.over) {
            if (fills or !self.color_when_full) writeColor(src, true, pixel);
        } else if (joins) {
            const mine: Color = @splat(@intCast(eighths));
            const theirs: Color = @splat(@intCast(stored));
            var mixed = @divTrunc(src * mine + spread16(old) * theirs, mine + theirs);
            mixed[3] = src[3];
            writeColor(mixed, false, pixel);
        } else writeColor(src, false, pixel);
        const now = switch (self.store) {
            .clamp => if (joins) sum else eighths,
            .wrap => (sum - 1 & 7) + 1,
            .full => 8,
            .save => stored,
        };
        entry.* = coverage_mod.pack(std.mem.readInt(u16, pixel, .big), now);
        return true;
    }
};

const native_little = @import("builtin").cpu.arch.endian() == .little;

/// A 16-bit pixel as red, green, blue, and alpha bytes from the low end up.
inline fn expand16(pix: u16) u32 {
    const p: u32 = pix;
    const fives = (p >> 11 & 31) | (p >> 6 & 31) << 8 | (p >> 1 & 31) << 16;
    return fives << 3 | (fives >> 2 & 0x070707) | (0 -% (p & 1)) << 24;
}

inline fn bytesOf(word: u32) @Vector(4, u8) {
    return @bitCast(if (native_little) word else @byteSwap(word));
}

inline fn spread16(pix: u16) Color {
    return bytesOf(expand16(pix));
}

/// Wrap and clamp rules of one tile axis, worked out once. `at` gives what `tileIndex` gives.
const Axis = struct {
    origin: i32,
    min: i32,
    max: i32,
    bits: i32,
    /// The bit that selects a mirrored copy. 0 without mirror.
    fold: i32,

    fn of(lo: u12, hi: u12, mask: u4, mirror: bool, clamp_edge: bool) ?Axis {
        const start: i32 = lo >> 2;
        const end = @as(i32, hi >> 2) - start;
        if (end < 0) return null;
        const size = @as(i32, 1) << mask;
        var axis = Axis{ .origin = start, .min = 0, .max = end, .bits = -1, .fold = 0 };
        if (clamp_edge) {
            if (mask != 0) axis.bits = size - 1;
        } else if (mask != 0) {
            axis.min = std.math.minInt(i32);
            axis.max = std.math.maxInt(i32);
            axis.bits = if (mirror) size * 2 - 1 else size - 1;
            axis.fold = if (mirror) size else 0;
        } else if (end == 0) axis.max = std.math.maxInt(i32);
        return axis;
    }

    inline fn at(self: *const Axis, coord: i32) i32 {
        const index = @min(@max(coord - self.origin, self.min), self.max) & self.bits;
        return if (index & self.fold != 0) index ^ self.bits else index;
    }
};

/// One tile ready to sample.
const Sampler = struct {
    tile: Tile,
    s: Axis,
    t: Axis,
    base: u32,
    stride: u32,
    empty: bool,
    direct: bool,

    fn of(tile: Tile) Sampler {
        const none = Axis{ .origin = 0, .min = 0, .max = 0, .bits = 0, .fold = 0 };
        const s = Axis.of(tile.sl, tile.sh, tile.mask_s, tile.mirror_s, tile.clamp_s);
        const t = Axis.of(tile.tl, tile.th, tile.mask_t, tile.mirror_t, tile.clamp_t);
        return .{
            .tile = tile,
            .s = s orelse none,
            .t = t orelse none,
            .base = @as(u32, tile.address) * 8,
            .stride = @as(u32, tile.line) * 8,
            .empty = s == null or t == null,
            .direct = tile.format == 0 and tile.size == 2 and tile.line != 0,
        };
    }

    /// Bilinear sample. A point sample leaves a hard edge between texel rows, which reads as a horizontal line across the face.
    inline fn filter(self: *const Sampler, rdp: *const Rdp, s: TexPos, t: TexPos, filt: u2) ?Color {
        // An axis has no index only when the tile is empty.
        if (self.empty) return null;
        const ss = shiftPos(s, self.tile.shift_s);
        const tt = shiftPos(t, self.tile.shift_t);
        const sf: u8 = if (filt == 3) 128 else ss.f;
        const tf: u8 = if (filt == 3) 128 else tt.f;
        // Neighbors share a row or a column, so each wrap or clamp is worked out once.
        const s0 = self.s.at(ss.i);
        const s1 = self.s.at(ss.i + 1);
        const t0 = self.t.at(tt.i);
        const t1 = self.t.at(tt.i + 1);
        if (self.direct) {
            const row0 = self.base + @as(u32, @intCast(t0)) * self.stride;
            const row1 = self.base + @as(u32, @intCast(t1)) * self.stride;
            // Odd rows exchange the halves of each 64-bit word, as in `tmemOdd`.
            const odd0 = @as(u32, @intCast(t0 & 1)) << 2;
            const odd1 = @as(u32, @intCast(t1 & 1)) << 2;
            const left = @as(u32, @intCast(s0)) * 2;
            const right = @as(u32, @intCast(s1)) * 2;
            if (@max(row0, row1) + @max(left, right) + 2 <= 4096) {
                return blendTexels(.{
                    texel16(&rdp.tmem, (row0 + left) ^ odd0),
                    texel16(&rdp.tmem, (row0 + right) ^ odd0),
                    texel16(&rdp.tmem, (row1 + left) ^ odd1),
                    texel16(&rdp.tmem, (row1 + right) ^ odd1),
                }, sf, tf);
            }
        }
        return self.filterOther(rdp, s0, s1, t0, t1, sf, tf);
    }

    noinline fn filterOther(self: *const Sampler, rdp: *const Rdp, s0: i32, s1: i32, t0: i32, t1: i32, sf: u8, tf: u8) ?Color {
        // The formats game meshes use pick their decoder once for the four texels.
        return switch (@as(u5, self.tile.format) << 2 | self.tile.size) {
            inline 0 << 2 | 2, 2 << 2 | 0, 2 << 2 | 1, 3 << 2 | 0, 3 << 2 | 1, 3 << 2 | 2, 4 << 2 | 0, 4 << 2 | 1 => |kind| blk: {
                var fixed = self.tile;
                fixed.format = kind >> 2;
                fixed.size = kind & 3;
                break :blk blendFour(rdp, fixed, s0, s1, t0, t1, sf, tf);
            },
            else => blendFour(rdp, self.tile, s0, s1, t0, t1, sf, tf),
        };
    }
};

inline fn texel16(tmem: *const [4096]u8, at: u32) u32 {
    return expand16(std.mem.readInt(u16, tmem[at..][0..2], .big));
}

/// Four texels, as two rows of two, blended by the fractions toward the right and the lower one.
inline fn blendTexels(texels: @Vector(4, u32), sf: u8, tf: u8) Color {
    const Row = @Vector(8, u16);
    const eight: @Vector(8, u4) = @splat(8);
    const all: @Vector(16, u16) = @as(@Vector(16, u8), @bitCast(if (native_little) texels else @byteSwap(texels)));
    const near: Row = @shuffle(u16, all, undefined, [8]i32{ 0, 1, 2, 3, 8, 9, 10, 11 });
    const far: Row = @shuffle(u16, all, undefined, [8]i32{ 4, 5, 6, 7, 12, 13, 14, 15 });
    const rows = (near * @as(Row, @splat(256 - @as(u16, sf))) + far * @as(Row, @splat(sf))) >> eight;
    const Wide = @Vector(4, u16);
    const top: Wide = @shuffle(u16, rows, undefined, [4]i32{ 0, 1, 2, 3 });
    const low: Wide = @shuffle(u16, rows, undefined, [4]i32{ 4, 5, 6, 7 });
    return @intCast((top * @as(Wide, @splat(256 - @as(u16, tf))) + low * @as(Wide, @splat(tf))) >> @splat(8));
}

/// The nearer pixel wins, and an equal depth stays except on a translucent surface. Cleared depth takes any pixel.
/// Only a decal may sit behind the stored depth, by up to the depth slope. That slope is huge on a triangle seen nearly edge-on, so allowing it elsewhere lets hidden triangles show through as specks.
fn depthPasses(zmode: u2, depth: u16, old: u16, slope: u16) bool {
    if (depth < old) return true;
    if (zmode == 3) return depth - old <= slope;
    if (old >= cleared_depth) return true;
    return zmode != 2 and depth == old;
}

/// Games clear the depth image to this value, the farthest one its format holds.
const cleared_depth: u16 = 0xFFFC;

/// The coefficient is 16.16. The compare uses the 15.3 field in bits 30:13, stored two bits coarser.
fn depthBits(z: i64) u16 {
    if (z <= 0) return 0xFFFF;
    const field = z >> 13;
    if (field >= 0x3FFFF) return 0xFFFF;
    return @intCast(@as(u32, @intCast(field)) >> 2);
}

fn dzBand(dzdx: i64, dzde: i64) u16 {
    const across: u64 = @abs(dzdx >> 15);
    const down: u64 = @abs(dzde >> 15);
    const band = @max(across, down);
    if (band == 0) return 1;
    if (band > 0xFFFF) return 0xFFFF;
    return @intCast(band);
}

fn fit32(v: i64) i32 {
    if (v > std.math.maxInt(i32)) return std.math.maxInt(i32);
    if (v < std.math.minInt(i32)) return std.math.minInt(i32);
    return @intCast(v);
}

/// Edge at subpixel `k` of this scanline. The walker holds the position at subpixel 0.
fn atSub(pos: i64, slope: i64, k: i32) i64 {
    if (k == 0) return pos;
    return pos + @divFloor(slope * @as(i64, k), 4);
}

fn nudge(edge_v: i64, slope: i64, shift: i64) i64 {
    return edge_v + @divFloor(slope * shift, 4);
}

/// A clear texel is not painted when alpha compare is on, coverage comes from the texel alpha,
/// or alpha selects coverage. Intensity texels have no alpha channel.
fn rejectsClear(modes: u64, alpha: u8, has_alpha: bool) bool {
    if (alpha != 0 or !has_alpha) return false;
    if ((modes & 1) != 0) return true;
    // Bit 12 CVG_X_ALPHA, bit 13 ALPHA_CVG_SEL — Paper Mario logo / TEX_EDGE sprites.
    return (modes & (@as(u64, 0x3) << 12)) != 0;
}

/// Blend incoming color with the pixel already stored. Matches the common XLU mux, and also
/// force-blend modes that Paper Mario uses for translucent paper (otherwise a=0 chroma paints).
fn blendOver(modes: u64, src: Rgb, dst: Rgb) Rgb {
    const color_in: u2 = @truncate(modes >> 30);
    const alpha_in: u2 = @truncate(modes >> 26);
    const color_mem: u2 = @truncate(modes >> 22);
    const alpha_mem: u2 = @truncate(modes >> 18);
    const force = (modes & (@as(u64, 1) << 14)) != 0;
    const xlu = color_in == 0 and alpha_in == 0 and color_mem == 1 and alpha_mem == 0;
    if (!xlu and !force) return src;
    const a: u16 = src.a;
    if (a >= 255) return src;
    if (a == 0) return dst;
    const inv: u16 = 255 - a;
    return .{
        .r = @intCast((@as(u16, src.r) * a + @as(u16, dst.r) * inv) / 255),
        .g = @intCast((@as(u16, src.g) * a + @as(u16, dst.g) * inv) / 255),
        .b = @intCast((@as(u16, src.b) * a + @as(u16, dst.b) * inv) / 255),
        .a = src.a,
    };
}

fn storedRgb(rdram: []const u8, at: usize, wide: bool) Rgb {
    if (wide) return .{ .r = rdram[at], .g = rdram[at + 1], .b = rdram[at + 2], .a = rdram[at + 3] };
    const pixel = std.mem.readInt(u16, rdram[at..][0..2], .big);
    return .{
        .r = expand5(@truncate(pixel >> 11)),
        .g = expand5(@truncate(pixel >> 6)),
        .b = expand5(@truncate(pixel >> 1)),
        .a = if (pixel & 1 == 0) 0 else 255,
    };
}

fn writeRgb(modes: u64, src: Rgb, rdram: []u8, at: usize, wide: bool) void {
    const out = blendOver(modes, src, storedRgb(rdram, at, wide));
    if (wide) {
        rdram[at] = out.r;
        rdram[at + 1] = out.g;
        rdram[at + 2] = out.b;
        rdram[at + 3] = out.a;
        return;
    }
    var color = pack555(out.r, out.g, out.b);
    if (out.a != 0) color |= 1;
    std.mem.writeInt(u16, rdram[at..][0..2], color, .big);
}

/// Step a coefficient from the fractional y where it was stored onto the integer scanline.
fn pull(value: i64, slope: i64, frac: i32) i64 {
    if (frac == 0) return value;
    return value - @divFloor(slope * @as(i64, frac), 4);
}

/// `(numer << shift) / denom` without a 128-bit divide. A coefficient that fits stays in one 64-bit division. A wider positive one splits into quotient and remainder. A wider negative one uses the wide divide and saturates.
fn divTruncShift(numer: i64, comptime shift: u6, denom: i64) i64 {
    return divShift(numer, shift, denom, false);
}

fn divFloorShift(numer: i64, comptime shift: u6, denom: i64) i64 {
    return divShift(numer, shift, denom, true);
}

fn divShift(numer: i64, comptime shift: u6, denom: i64, floor: bool) i64 {
    const w: i64 = if (denom == 0) 1 else denom;
    if (w > 0) {
        const lim = std.math.maxInt(i64) >> shift;
        if (numer <= lim and numer >= -lim) {
            const shifted = numer << shift;
            return if (floor) @divFloor(shifted, w) else @divTrunc(shifted, w);
        }
        if (numer >= 0 and w <= lim) {
            const q = if (floor) @divFloor(numer, w) else @divTrunc(numer, w);
            const r: i64 = @intCast(@as(i128, numer) - @as(i128, q) * w);
            const frac = if (floor) @divFloor(r << shift, w) else @divTrunc(r << shift, w);
            const base = @shlWithOverflow(q, shift);
            if (base[1] != 0) return std.math.maxInt(i64);
            const sum = @addWithOverflow(base[0], frac);
            if (sum[1] != 0) return std.math.maxInt(i64);
            return sum[0];
        }
    }
    const wide = if (floor)
        @divFloor(@as(i128, numer) << shift, @as(i128, w))
    else
        @divTrunc(@as(i128, numer) << shift, @as(i128, w));
    if (wide > std.math.maxInt(i64)) return std.math.maxInt(i64);
    if (wide < std.math.minInt(i64)) return std.math.minInt(i64);
    return @intCast(wide);
}

/// One pixel to the right adds the slope exactly. The 16.16 step divides out, so the running value matches `along`.
fn satAdd(value: i64, delta: i64) i64 {
    return value +| delta;
}

/// Attribute at the left of pixel x. The coefficient is valid on the major edge, whose fraction is kept.
fn along(base: i64, dedx: i64, x: i32, edge_x: i64) i64 {
    const near = (@as(i64, x) << 16) - edge_x;
    // Most spans fit in 64 bits.
    const half_range = std.math.maxInt(i32);
    if (@abs(near) <= half_range and @abs(dedx) <= half_range and @abs(base) <= 1 << 61) {
        return base + @divTrunc(near * dedx, 0x10000);
    }
    const dist: i128 = near;
    const stepped = @divTrunc(dist * @as(i128, dedx), 0x10000);
    const sum = @as(i128, base) + stepped;
    if (sum > std.math.maxInt(i64)) return std.math.maxInt(i64);
    if (sum < std.math.minInt(i64)) return std.math.minInt(i64);
    return @intCast(sum);
}

/// The span of one subpixel row, and where its major edge sits.
const Reach = struct {
    left: i64 = 0,
    right: i64 = 0,
    major: i64 = 0,
    k: i32 = 0,

    /// Depth at pixel x, held between the two edges. `edge_z` is the depth on the major edge at the top of the row.
    fn depth(self: Reach, edge_z: i64, dzdx: i64, dzde: i64, x: i32) i64 {
        const at = @min(@max(@as(i64, x) << 16, self.left), self.right);
        return along(nudge(edge_z, dzde, self.k), dzdx, 0, self.major - at);
    }

    /// Four attributes at pixel x, held between the two edges like `depth`.
    fn values(self: Reach, edge_v: Four, dedx: Four, dede: Four, x: i32) Four {
        const at = @min(@max(@as(i64, x) << 16, self.left), self.right);
        var base: Four = undefined;
        inline for (0..4) |i| base[i] = nudge(edge_v[i], dede[i], self.k);
        return alongFour(base, dedx, 0, self.major - at);
    }

    /// The row whose span holds pixel x, or the closest one.
    fn nearest(rows: []const Reach, x: i32) Reach {
        const at = @as(i64, x) << 16;
        var best = rows[0];
        var best_gap: i64 = std.math.maxInt(i64);
        for (rows) |row| {
            const gap = @max(row.left - at, at - row.right, 0);
            if (gap < best_gap) {
                best_gap = gap;
                best = row;
            }
        }
        return best;
    }
};

/// First pixel the edge crosses, and the first pixel past the right edge.
fn spanLo(bound: i32) i32 {
    return @intCast(@divFloor(@as(i64, bound), 0x10000));
}

fn spanHi(bound: i32) i32 {
    const v: i64 = bound;
    const whole = @divFloor(v, 0x10000);
    if (@mod(v, 0x10000) == 0) return @intCast(whole);
    return @intCast(whole + 1);
}

/// First pixel whose center lies on or to the right of a 16.16 edge.
fn coverFrom(bound: i32) i32 {
    const adj = @as(i64, bound) - 0x8000;
    if (adj >= 0) {
        if (adj & 0xFFFF == 0) return @intCast(adj >> 16);
        return @intCast((adj >> 16) + 1);
    }
    return @intCast(@divTrunc(adj, 0x10000));
}

fn coeff32(hi_word: u64, hi_shift: u6, lo_word: u64, lo_shift: u6) i64 {
    const hi = lane16(hi_word, hi_shift);
    const lo: u16 = @truncate(lo_word >> lo_shift);
    return (@as(i64, hi) << 16) | lo;
}

/// Texel index. Without perspective the coefficient is s10.5 in the high bits (`>> 21`).
/// With perspective the screen value is `(s << 10) / w`, the same scale the title mesh needs
/// before a 16-pixel run reaches the next texel.
fn projectTexel(numer: i64, denom: i64, persp: bool) i32 {
    const raw: i64 = if (!persp) numer >> 21 else divTruncShift(numer, 10, denom);
    if (raw > 4095) return 4095;
    if (raw < -4096) return -4096;
    return @intCast(raw);
}

const TexPos = struct { i: i32, f: u8 };

/// Texel index plus the fraction toward the next texel. Eight fraction bits sit under the same integer `projectTexel` returns.
fn projectFixed(numer: i64, denom: i64, persp: bool) TexPos {
    const q: i64 = if (!persp) numer >> 13 else divFloorShift(numer, 18, denom);
    return .{ .i = @intCast(std.math.clamp(q >> 8, -4096, 4095)), .f = @truncate(@as(u64, @bitCast(q))) };
}

fn shiftPos(pos: TexPos, shift: u4) TexPos {
    if (shift == 0) return pos;
    const bits = (@as(i32, pos.i) << 8) | pos.f;
    const moved: i32 = if (shift < 11) bits >> @intCast(shift) else bits << @intCast(@as(u5, 16) - shift);
    return .{ .i = moved >> 8, .f = @truncate(@as(u32, @bitCast(moved))) };
}

inline fn blendFour(self: *const Rdp, tile: Tile, s0: i32, s1: i32, t0: i32, t1: i32, sf: u8, tf: u8) ?Color {
    const c00 = texelAt(self, tile, s0, t0) orelse return null;
    const c10 = texelAt(self, tile, s1, t0) orelse c00;
    const c01 = texelAt(self, tile, s0, t1) orelse c00;
    const c11 = texelAt(self, tile, s1, t1) orelse c10;
    return blendTexels(.{ packed32(c00), packed32(c10), packed32(c01), packed32(c11) }, sf, tf);
}

inline fn packed32(c: Rgb) u32 {
    return c.r | @as(u32, c.g) << 8 | @as(u32, c.b) << 16 | @as(u32, c.a) << 24;
}

fn rgba16(pix: u16) Rgb {
    return .{
        .r = expand5(@truncate(pix >> 11)),
        .g = expand5(@truncate(pix >> 6)),
        .b = expand5(@truncate(pix >> 1)),
        .a = if (pix & 1 == 0) 0 else 255,
    };
}

fn clampChan(value: i64) u8 {
    const whole = value >> 16;
    if (whole <= 0) return 0;
    if (whole > 255) return 255;
    return @intCast(whole);
}

fn fieldOf(word: u64, hi: u6, lo: u6) u32 {
    return @intCast((word >> lo) & ((@as(u64, 1) << @intCast(hi - lo + 1)) - 1));
}

const CycleIn = struct { a: u32, b: u32, c: u32, d: u32, aa: u32, ab: u32, ac: u32, ad: u32 };

fn cycleIn(word: u64, second: bool) CycleIn {
    if (!second) return .{
        .a = fieldOf(word, 55, 52),
        .c = fieldOf(word, 51, 47),
        .b = fieldOf(word, 31, 28),
        .d = fieldOf(word, 17, 15),
        .aa = fieldOf(word, 46, 44),
        .ac = fieldOf(word, 43, 41),
        .ab = fieldOf(word, 14, 12),
        .ad = fieldOf(word, 11, 9),
    };
    return .{
        .a = fieldOf(word, 40, 37),
        .c = fieldOf(word, 36, 32),
        .b = fieldOf(word, 27, 24),
        .d = fieldOf(word, 8, 6),
        .aa = fieldOf(word, 23, 21),
        .ac = fieldOf(word, 20, 18),
        .ab = fieldOf(word, 5, 3),
        .ad = fieldOf(word, 2, 0),
    };
}

fn oneColor() Rgb {
    return .{ .r = 255, .g = 255, .b = 255, .a = 255 };
}

fn colorOf(self: *const Rdp, id: u32, texel: Rgb, texel1: Rgb, shade: Rgb, combined: Rgb) Rgb {
    return switch (id) {
        0 => combined,
        1 => texel,
        2 => texel1,
        3 => .{ .r = self.prim_r, .g = self.prim_g, .b = self.prim_b, .a = self.prim_a },
        4 => shade,
        5 => .{ .r = self.env_r, .g = self.env_g, .b = self.env_b, .a = self.env_a },
        6 => oneColor(),
        else => .{ .r = 0, .g = 0, .b = 0, .a = 0 },
    };
}

fn mixCh(a: i32, b: i32, c: i32, d: i32) u8 {
    var value = @divTrunc((a - b) * c, 256) + d;
    if (value < 0) value = 0;
    if (value > 255) value = 255;
    return @intCast(value);
}

/// Alpha multiplier. Mux 6 is the primitive LOD fraction, not 1. Mux 7 is zero.
fn scale(self: *const Rdp, mux: u32, ch: u8) i32 {
    if (mux == 6) return self.prim_lod;
    if (mux == 7) return 0;
    return ch;
}

/// Multiplier for one combiner channel. Sources 7 and above are a single alpha, shared by red, green, and blue. Shade alpha is 11, so a lit logo stays the texel instead of turning black.
fn factor(self: *const Rdp, mux: u32, channel: u8, texel: Rgb, texel1: Rgb, shade: Rgb, combined: Rgb) i32 {
    if (mux == 6) return 256;
    if (mux >= 16) return 0;
    if (mux >= 7) {
        const alpha: u8 = switch (mux) {
            7 => combined.a,
            8 => texel.a,
            9 => texel1.a,
            10 => self.prim_a,
            11 => shade.a,
            12 => self.env_a,
            14 => self.prim_lod,
            else => 0,
        };
        return alpha;
    }
    return channel;
}

fn evalCycle(self: *const Rdp, inn: *const CycleIn, texel: Rgb, texel1: Rgb, shade: Rgb, combined: Rgb) Rgb {
    const a = colorOf(self, if (inn.a >= 8) 31 else inn.a, texel, texel1, shade, combined);
    const b = colorOf(self, if (inn.b >= 8) 31 else inn.b, texel, texel1, shade, combined);
    const c = colorOf(self, inn.c, texel, texel1, shade, combined);
    const d = colorOf(self, inn.d, texel, texel1, shade, combined);
    const aa = colorOf(self, inn.aa, texel, texel1, shade, combined);
    const ab = colorOf(self, inn.ab, texel, texel1, shade, combined);
    const ac = colorOf(self, inn.ac, texel, texel1, shade, combined);
    const ad = colorOf(self, inn.ad, texel, texel1, shade, combined);
    return .{
        .r = mixCh(a.r, b.r, factor(self, inn.c, c.r, texel, texel1, shade, combined), d.r),
        .g = mixCh(a.g, b.g, factor(self, inn.c, c.g, texel, texel1, shade, combined), d.g),
        .b = mixCh(a.b, b.b, factor(self, inn.c, c.b, texel, texel1, shade, combined), d.b),
        .a = mixCh(aa.a, ab.a, scale(self, inn.ac, ac.a), ad.a),
    };
}

/// The combiner word split into its inputs. A primitive decodes it once, not once per pixel.
const Mixer = struct {
    first: CycleIn,
    second: CycleIn,
    two: bool,

    fn of(self: *const Rdp) Mixer {
        return .{
            .first = cycleIn(self.combine, false),
            .second = cycleIn(self.combine, true),
            .two = @as(u2, @truncate(self.modes >> 52)) == 1,
        };
    }
};

fn mixedColor(self: *const Rdp, mixer: *const Mixer, texel: Rgb, texel1: Rgb, shade: Rgb) Rgb {
    var combined = Rgb{ .r = 0, .g = 0, .b = 0, .a = 0 };
    if (mixer.two) combined = evalCycle(self, &mixer.first, texel, texel1, shade, combined);
    // The second cycle keeps the primitive tile. OoT's second cycle multiplies the first result by shade and does not read TEXEL1.
    return evalCycle(self, &mixer.second, texel, texel1, shade, combined);
}

/// The combiner word turned into indexes over one table of sources, so a pixel evaluates it without a branch per input. The result is what `mixedColor` gives.
const Combiner = struct {
    /// 0 combined, 1 texel, 2 next texel, 3 primitive, 4 shade, 5 environment, 6 one, 7 zero. 8 is 256. 9 through 15 are single values in every channel: the alpha of combined, texel, next texel, primitive, shade, and environment, then the primitive LOD fraction.
    sources: [16]Color,
    first: Inputs,
    second: Inputs,
    two: bool,
    reads_texel1: bool,

    const Inputs = struct {
        a: u4,
        b: u4,
        c: u4,
        d: u4,
        aa: u4,
        ab: u4,
        ac: u4,
        ad: u4,

        fn of(in: CycleIn) Inputs {
            return .{
                .a = if (in.a >= 8) 7 else @intCast(in.a),
                .b = if (in.b >= 8) 7 else @intCast(in.b),
                // The same sources as `factor`.
                .c = switch (in.c) {
                    0...5 => @intCast(in.c),
                    6 => 8,
                    7...12 => @intCast(in.c + 2),
                    14 => 15,
                    else => 7,
                },
                .d = @intCast(in.d),
                .aa = @intCast(in.aa),
                .ab = @intCast(in.ab),
                // The same sources as `scale`.
                .ac = if (in.ac == 6) 15 else @intCast(in.ac),
                .ad = @intCast(in.ad),
            };
        }

        fn reads(self: Inputs, source: u4, alpha: u4) bool {
            const all = [_]u4{ self.a, self.b, self.c, self.d, self.aa, self.ab, self.ac, self.ad };
            for (all) |index| if (index == source or index == alpha) return true;
            return false;
        }
    };

    fn of(rdp: *const Rdp) Combiner {
        const mixer = Mixer.of(rdp);
        const second = Inputs.of(mixer.second);
        const first = Inputs.of(mixer.first);
        var out = Combiner{
            .sources = @splat(@splat(0)),
            .first = first,
            .second = second,
            .two = mixer.two,
            .reads_texel1 = first.reads(2, 11) or second.reads(2, 11),
        };
        out.sources[3] = .{ rdp.prim_r, rdp.prim_g, rdp.prim_b, rdp.prim_a };
        out.sources[5] = .{ rdp.env_r, rdp.env_g, rdp.env_b, rdp.env_a };
        out.sources[6] = @splat(255);
        out.sources[8] = @splat(256);
        out.sources[12] = @splat(rdp.prim_a);
        out.sources[14] = @splat(rdp.env_a);
        out.sources[15] = @splat(rdp.prim_lod);
        return out;
    }

    inline fn setTexel(self: *Combiner, color: Color) void {
        self.sources[1] = color;
        self.sources[10] = @splat(color[3]);
    }

    inline fn setTexel1(self: *Combiner, color: Color) void {
        self.sources[2] = color;
        self.sources[11] = @splat(color[3]);
    }

    inline fn setShade(self: *Combiner, color: Color) void {
        self.sources[4] = color;
        self.sources[13] = @splat(color[3]);
    }

    inline fn mix(self: *Combiner) Color {
        if (self.two) {
            self.sources[0] = @splat(0);
            self.sources[9] = @splat(0);
            const combined = self.cycle(&self.first);
            self.sources[0] = combined;
            self.sources[9] = @splat(combined[3]);
        }
        return self.cycle(&self.second);
    }

    inline fn cycle(self: *const Combiner, in: *const Inputs) Color {
        const a = self.pick(in.a, in.aa);
        const b = self.pick(in.b, in.ab);
        const c = self.pick(in.c, in.ac);
        const d = self.pick(in.d, in.ad);
        const product = (a - b) * c;
        // Divide by 256 toward zero.
        const eighth = (product + ((product >> @splat(31)) & @as(Color, @splat(255)))) >> @splat(8);
        return @min(@max(eighth + d, @as(Color, @splat(0))), @as(Color, @splat(255)));
    }

    inline fn pick(self: *const Combiner, color: u4, alpha: u4) Color {
        return @select(i32, @Vector(4, bool){ true, true, true, false }, self.sources[color], self.sources[alpha]);
    }
};

fn modulate(texel: Rgb, shade: Rgb) Rgb {
    return .{
        .r = @intCast((@as(u16, texel.r) * shade.r) >> 8),
        .g = @intCast((@as(u16, texel.g) * shade.g) >> 8),
        .b = @intCast((@as(u16, texel.b) * shade.b) >> 8),
        .a = if (texel.a != 0 and shade.a != 0) 255 else 0,
    };
}

fn zRead(self: *const Rdp, x: i32, y: i32, rdram: []const u8) ?u16 {
    const at = imageByte(self.z_addr, self.z_width, x, y, 2, rdram.len) orelse return null;
    return std.mem.readInt(u16, rdram[at..][0..2], .big);
}

fn zWrite(self: *const Rdp, x: i32, y: i32, depth: u16, rdram: []u8) void {
    const at = imageByte(self.z_addr, self.z_width, x, y, 2, rdram.len) orelse return;
    std.mem.writeInt(u16, rdram[at..][0..2], depth, .big);
}

fn lane16(word: u64, shift: u6) i32 {
    const raw: u16 = @truncate(word >> shift);
    if (raw & 0x8000 != 0) return @as(i32, raw) - 0x10000;
    return raw;
}

fn primRgb(self: *const Rdp) Rgb {
    if (!self.prim_set) return .{ .r = 0, .g = 0, .b = 0, .a = 0 };
    return .{ .r = self.prim_r, .g = self.prim_g, .b = self.prim_b, .a = self.prim_a };
}

/// Shade for a texture rectangle: primitive when set, otherwise opaque white.
fn rectShade(self: *const Rdp) Rgb {
    if (self.prim_set) return primRgb(self);
    return oneColor();
}

/// Apply the combiner to a rectangle texel. Without a combine word the texel is painted as-is.
fn rectPixel(self: *const Rdp, mixer: *const Mixer, texel: Rgb) Rgb {
    if (!self.combine_set) return texel;
    // Exact modulate-by-primitive word keeps the historical >> 8 channel scale.
    if (self.combine == combine_mod and self.prim_set) {
        return .{
            .r = @intCast((@as(u16, texel.r) * self.prim_r) >> 8),
            .g = @intCast((@as(u16, texel.g) * self.prim_g) >> 8),
            .b = @intCast((@as(u16, texel.b) * self.prim_b) >> 8),
            .a = texel.a,
        };
    }
    return mixedColor(self, mixer, texel, texel, rectShade(self));
}

fn shiftTexel(coord: i32, shift: u4) i32 {
    if (shift == 0) return coord;
    if (shift < 11) return coord >> @intCast(shift);
    return coord << @intCast(@as(u5, 16) - shift);
}

fn gameCoord(coord: i32, mask: u4, mirror: bool, clamp_edge: bool, lo: u12, hi: u12) ?i32 {
    // Clamp is the tile edge. Wrap uses mirror/mask. Both set: clamp only (no mirror), then
    // mask the address so CI atlas tiles still hit TMEM while curtain mirror does not sawtooth.
    const start: i32 = @intCast(lo >> 2);
    const end: i32 = @intCast(hi >> 2);
    if (clamp_edge) {
        if (end < start) return null;
        var c = coord;
        if (c < start) c = start;
        if (c > end) c = end;
        if (mask != 0) {
            const bits: i32 = (@as(i32, 1) << @intCast(mask)) - 1;
            return c & bits;
        }
        return c;
    }
    if (mask != 0) {
        const size: i32 = @as(i32, 1) << @intCast(mask);
        if (!mirror) {
            if (coord >= 0) return coord & (size - 1);
            return @mod(coord, size);
        }
        const period = size * 2;
        const wrapped = if (coord >= 0) coord & (period - 1) else @mod(coord, period);
        if (wrapped >= size) return period - 1 - wrapped;
        return wrapped;
    }
    var c = coord;
    // A tile origin above zero leaves edge samples below the tile. Dropping them opens black gaps, as on OoT's night sky.
    if (c < start) c = start;
    if (end > start and c > end) c = end;
    return c;
}

/// Tile-space index. The RDP subtracts SL/TL before clamp and mask, so a masked tile whose origin is not zero still lands in TMEM.
fn tileIndex(coord: i32, lo: u12, hi: u12, mask: u4, mirror: bool, clamp_edge: bool) ?i32 {
    const start: i32 = @intCast(lo >> 2);
    const end: i32 = @intCast(hi >> 2);
    if (end < start) return null;
    const span: u12 = @intCast((end - start) << 2);
    return gameCoord(coord - start, mask, mirror, clamp_edge, 0, span);
}

fn gameTexel(self: *const Rdp, tile: Tile, s: i32, t: i32) ?Rgb {
    const tt = tileIndex(t, tile.tl, tile.th, tile.mask_t, tile.mirror_t, tile.clamp_t) orelse return null;
    const ss = tileIndex(s, tile.sl, tile.sh, tile.mask_s, tile.mirror_s, tile.clamp_s) orelse return null;
    return decodeTexel(self, tile, ss, tt);
}

fn paintTriangle(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    // Depth triangles, and a shaded texture with no depth. The file-select hand is
    // G_RM_AA_TEX_EDGE: textured, shaded, and not in the Z buffer.
    if (op & 1 != 0 or (op & 6) == 6) {
        paintGame(self, op, words, rdram);
        return;
    }
    if (op & 4 != 0) return paintShade(self, words, rdram);
    const cycle: u2 = @truncate(self.modes >> 52);
    if (cycle != 0 or op & 2 == 0 or op & 1 != 0) return;
    if (!self.color_set) return;
    if (self.color_format != 0 or self.color_size != 2) return error.Refused;
    const header = words[0];
    const tile = self.tiles[@as(u3, @truncate(header >> 48))];
    // Perspective, a combiner tile, or alpha compare is outside the plain 16-bit fixture path.
    if (((self.modes >> 51) & 1) == 1 or ((self.modes >> 47) & 1) == 1 or (self.modes & 1) == 1 or !plain(tile)) {
        paintGame(self, op, words, rdram);
        return;
    }
    const tex_at: usize = 4;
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
    if (kind == 1) {
        if (op == 0x36 and (self.modes & (1 << 6)) != 0) return primitive(self, words[0], rdram);
        // One-cycle texture rectangles (Paper Mario paper sprites, HUD, and the wave 028 pin).
        if (op == 0x24 or op == 0x25) return copy(self, op, words, rdram);
        return;
    }
    if (!self.color_set) return;
    if (kind == 3) return fill(self, words[0], rdram);
    if (kind == 0) {
        if (op == 0x24 or op == 0x25) return copy(self, op, words, rdram);
        if (op != 0x36) return;
        return primitive(self, words[0], rdram);
    }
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
    // The same pixels `inside` accepts.
    const left = @max(bounds.ulx, edge(self.scissor_ulx, false));
    const right = @min(bounds.lrx, edge(self.scissor_lrx, true));
    const bottom = @min(bounds.lry, edge(self.scissor_lry, true) - 1);
    if (left > right) return;
    // A 16-bit row starting on an odd pixel starts with the low half.
    const color = if (bpp == 2 and left & 1 != 0) std.math.rotl(u32, self.fill_color, 16) else self.fill_color;
    const stored = std.mem.nativeToBig(u32, color);
    const nbytes = @as(usize, @intCast(right - left + 1)) * bpp;
    var y = @max(bounds.uly, edge(self.scissor_uly, false));
    while (y <= bottom) : (y += 1) {
        const row = rdram[dest(self, left, y, bpp, rdram.len).?..][0..nbytes];
        const pairs = std.mem.bytesAsSlice([4]u8, row[0 .. nbytes & ~@as(usize, 3)]);
        @memset(pairs, @bitCast(stored));
        // The same color can already be there with a partial coverage, and the check would miss the fill.
        if (bpp == 2 and self.coverage.len != 0) @memset(self.coverage[(@intFromPtr(row.ptr) - @intFromPtr(rdram.ptr)) / 2 ..][0 .. nbytes / 2], coverage_mod.whole);
        if (nbytes & 2 != 0) row[nbytes - 2 ..][0..2].* = @as([4]u8, @bitCast(stored))[0..2].*;
    }
}

const combine_env: u64 = 0xFCFFFFFF_FFFEFB7D;
const combine_mod: u64 = 0xFC41C683_FF8FFFFF;

fn rectColor(self: *const Rdp) ?Rgb {
    // Environment combine keeps the historical env pin. Any other combine (G_CC_PRIMITIVE
    // included) uses the primitive — Paper Mario speech-box fills set that word first.
    if (self.combine_set and self.combine == combine_env and self.env_set) {
        return .{ .r = self.env_r, .g = self.env_g, .b = self.env_b, .a = self.env_a };
    }
    if (!self.prim_set) return null;
    return primRgb(self);
}

fn primitive(self: *Rdp, word: u64, rdram: []u8) Error!void {
    if (self.color_format != 0 or self.color_size != 2) return error.Refused;
    const src = rectColor(self) orelse return;
    const bounds = covered(word) orelse return;
    if (!try fits(self, bounds, 2, rdram.len)) return error.Refused;
    // Image-read fades blend with the stored pixel by the rectangle alpha. A fixed half
    // blend leaves OoT's night fade at half brightness after the overlay alpha has fallen.
    const image_read = (self.modes & (1 << 6)) != 0;
    var y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            if (!nearer(self, x, y, rdram)) continue;
            const at = dest(self, x, y, 2, rdram.len).?;
            if (image_read and blendUsesAlpha(self.modes)) {
                writeRgb(self.modes, src, rdram, at, false);
            } else if (image_read) {
                const color = halfBlend(src.r, src.g, src.b, std.mem.readInt(u16, rdram[at..][0..2], .big));
                std.mem.writeInt(u16, rdram[at..][0..2], color, .big);
            } else if (blendUsesAlpha(self.modes)) {
                writeRgb(self.modes, src, rdram, at, false);
            } else {
                // Opaque fill keeps the 1-bit alpha clear, matching the historical RGB555 pin.
                std.mem.writeInt(u16, rdram[at..][0..2], pack555(src.r, src.g, src.b), .big);
            }
        }
    }
}

fn blendUsesAlpha(modes: u64) bool {
    const color_in: u2 = @truncate(modes >> 30);
    const alpha_in: u2 = @truncate(modes >> 26);
    const color_mem: u2 = @truncate(modes >> 22);
    const alpha_mem: u2 = @truncate(modes >> 18);
    const force = (modes & (@as(u64, 1) << 14)) != 0;
    const xlu = color_in == 0 and alpha_in == 0 and color_mem == 1 and alpha_mem == 0;
    return xlu or force;
}

fn nearer(self: *Rdp, x: i32, y: i32, rdram: []u8) bool {
    if ((self.modes & (1 << 4)) == 0) return true;
    // No depth image yet: still paint. Rejecting here dropped Paper Mario sprites.
    if (!self.z_set or self.z_size != 2) return true;
    const at = imageByte(self.z_addr, self.z_width, x, y, 2, rdram.len) orelse return true;
    const old = std.mem.readInt(u16, rdram[at..][0..2], .big);
    if (self.prim_z >= old) return false;
    if ((self.modes & (1 << 5)) != 0) std.mem.writeInt(u16, rdram[at..][0..2], self.prim_z, .big);
    return true;
}

fn imageByte(addr: u32, width: u32, x: i32, y: i32, bpp: u32, len: usize) ?usize {
    if (x < 0 or y < 0) return null;
    const at = @as(u64, addr) + (@as(u64, @intCast(y)) * width + @as(u64, @intCast(x))) * bpp;
    if (at + bpp > len) return null;
    return @intCast(at);
}

fn pack555(r: u8, g: u8, b: u8) u16 {
    return (@as(u16, r >> 3) << 11) | (@as(u16, g >> 3) << 6) | (@as(u16, b >> 3) << 1);
}

fn halfBlend(r: u8, g: u8, b: u8, pixel: u16) u16 {
    return pack555(
        half(r, expand5(@truncate(pixel >> 11))),
        half(g, expand5(@truncate(pixel >> 6))),
        half(b, expand5(@truncate(pixel >> 1))),
    );
}

fn half(left: u8, right: u8) u8 {
    return @intCast((@as(u16, left) + right) >> 1);
}

fn expand5(value: u5) u8 {
    return (@as(u8, value) << 3) | (@as(u8, value) >> 2);
}

const Rgb = struct { r: u8, g: u8, b: u8, a: u8 };

fn copy(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    if (words.len < 2) return error.Short;
    if (self.color_format != 0) return error.Refused;
    // Z-compare / image-read used to soft-refuse the whole blit. Paper Mario paper sprites
    // enable Z; paint them and honor nearer() when the compare bit is set.
    const tile = self.tiles[@as(u3, @truncate(words[0] >> 24))];
    if (!acceptedRect(tile)) return maskedRect(self, op, words, rdram);
    if (self.color_size != 2 and self.color_size != 3) return error.Refused;
    if (self.color_size == 3 and @as(u2, @truncate(self.modes >> 52)) != 0) return error.Refused;
    const wide = self.color_size == 3;
    const second = words[1];
    const s_raw: u16 = @truncate(second >> 48);
    const t_raw: u16 = @truncate(second >> 32);
    const dsdx: u16 = @truncate(second >> 16);
    const dtdy: u16 = @truncate(second);
    // Copy-mode lists use 0x1000 (4 texels/clock = 1 texel/pixel here) and inclusive edges.
    // One-cycle lists use 0x400 (1.0 in s5.10) and exclusive right/bottom edges — Paper Mario sprites.
    // Other s5.10 rates, including a negative dtdy, go through the general sampler in 1-cycle and 2-cycle.
    const cycle: u2 = @truncate(self.modes >> 52);
    const unit_step = dsdx == 0x400;
    if (dsdx != 0x1000 and !unit_step and !(dsdx == 0x2000 and self.color_size == 2 and tile.format == 0)) {
        if (cycle == 0 or cycle == 1) return maskedRect(self, op, words, rdram);
        return error.Refused;
    }
    const s_step: i32 = if (dsdx == 0x2000 and self.color_size == 2 and tile.format == 0) 2 else 1;
    if (dtdy != 0x0400) {
        // Cycle type 0 is 1-cycle. Excitebike flips HUD and title tiles with dtdy 0xFC00 (-1.0).
        if (cycle == 0 or cycle == 1) return maskedRect(self, op, words, rdram);
        return error.Refused;
    }
    if ((s_raw & 0x801F) != 0 or (t_raw & 0x801F) != 0) return error.Refused;
    const s0: i32 = @intCast((s_raw >> 5) & 0x3FF);
    const t0: i32 = @intCast((t_raw >> 5) & 0x3FF);
    const flip = op == 0x25;
    var bounds = covered(words[0]) orelse return;
    // One-cycle step 1.0 uses exclusive edges. Copy-style 0x1000 stays inclusive.
    if (unit_step) {
        if (bounds.lrx <= bounds.ulx or bounds.lry <= bounds.uly) return;
        bounds.lrx -= 1;
        bounds.lry -= 1;
    }
    const bpp: u32 = if (wide) 4 else 2;
    const has_alpha = tile.format != 4;
    if (!try fits(self, bounds, bpp, rdram.len)) return error.Refused;
    const mixer = Mixer.of(self);
    var y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            const texel = taken(self, tile, texelS(flip, s0, x, y, bounds, s_step), texelT(flip, t0, x, y, bounds)) orelse return error.Refused;
            if (rejectsClear(self.modes, texel.a, has_alpha)) continue;
        }
    }
    y = bounds.uly;
    while (y <= bounds.lry) : (y += 1) {
        var x = bounds.ulx;
        while (x <= bounds.lrx) : (x += 1) {
            if (!inside(self, x, y)) continue;
            if (!nearer(self, x, y, rdram)) continue;
            const texel = taken(self, tile, texelS(flip, s0, x, y, bounds, s_step), texelT(flip, t0, x, y, bounds)) orelse return error.Refused;
            // Copy mode ignores the combiner and writes the texel.
            const rgb = if (@as(u2, @truncate(self.modes >> 52)) == 2) texel else rectPixel(self, &mixer, texel);
            if (rejectsClear(self.modes, rgb.a, has_alpha)) continue;
            const at = dest(self, x, y, bpp, rdram.len).?;
            writeRgb(self.modes, rgb, rdram, at, wide);
        }
    }
}

/// A tile with a mask, mirror, or shift. s and t are s10.5. The steps are s5.10, the same units `rdp_texrect` divides by 1024.
fn maskedRect(self: *Rdp, op: u6, words: []const u64, rdram: []u8) Error!void {
    if (self.color_size != 2 and self.color_size != 3) return error.Refused;
    if (self.color_size == 3 and @as(u2, @truncate(self.modes >> 52)) != 0) return error.Refused;
    const tile = self.tiles[@as(u3, @truncate(words[0] >> 24))];
    if (tile.format == 1) return error.Refused;
    const second = words[1];
    const s_raw = sext16(@truncate(second >> 48));
    const t_raw = sext16(@truncate(second >> 32));
    const dsdx = sext16(@truncate(second >> 16));
    const dtdy = sext16(@truncate(second));
    const flip = op == 0x25;
    var bounds = covered(words[0]) orelse return;
    // One-cycle lists use exclusive edges (any s5.10 step). Copy mode stays inclusive.
    // Cycle type 0 is 1-cycle; type 1 is 2-cycle. Both use exclusive rectangle edges.
    const cycle: u2 = @truncate(self.modes >> 52);
    if (cycle == 0 or cycle == 1 or dsdx == 0x400) {
        if (bounds.lrx <= bounds.ulx or bounds.lry <= bounds.uly) return;
        bounds.lrx -= 1;
        bounds.lry -= 1;
    }
    const has_alpha = tile.format != 4;
    const wide = self.color_size == 3;
    const bpp: u32 = if (wide) 4 else 2;
    if (!try fits(self, bounds, bpp, rdram.len)) return error.Refused;
    const area = RectArea{
        .bounds = bounds,
        .s = (Axis.of(tile.sl, tile.sh, tile.mask_s, tile.mirror_s, tile.clamp_s) orelse return),
        .t = (Axis.of(tile.tl, tile.th, tile.mask_t, tile.mirror_t, tile.clamp_t) orelse return),
        .s_raw = s_raw << 5,
        .t_raw = t_raw << 5,
        // Copy mode counts dsdx in groups of four 16-bit texels, so 0x1000 is one texel.
        .s_step = if (cycle == 2) dsdx >> 2 else dsdx,
        .t_step = dtdy,
        .flip = flip,
        .wide = wide,
        .copies = cycle == 2,
        .drops_clear = rejectsClear(self.modes, 0, has_alpha),
    };
    // The formats sprites use pick their decoder once for the rectangle, not once per pixel.
    switch (@as(u5, tile.format) << 2 | tile.size) {
        inline 0 << 2 | 2, 2 << 2 | 0, 2 << 2 | 1, 3 << 2 | 0, 3 << 2 | 1, 3 << 2 | 2, 4 << 2 | 0, 4 << 2 | 1 => |kind| {
            var fixed = tile;
            fixed.format = kind >> 2;
            fixed.size = kind & 3;
            paintRect(self, fixed, &area, rdram);
        },
        else => paintRect(self, tile, &area, rdram),
    }
}

/// What every pixel of one texture rectangle shares.
const RectArea = struct {
    bounds: Bounds,
    s: Axis,
    t: Axis,
    s_raw: i32,
    t_raw: i32,
    s_step: i32,
    t_step: i32,
    flip: bool,
    wide: bool,
    copies: bool,
    drops_clear: bool,
};

inline fn paintRect(self: *Rdp, tile: Tile, area: *const RectArea, rdram: []u8) void {
    const bounds = area.bounds;
    const x0 = @max(bounds.ulx, edge(self.scissor_ulx, false), 0);
    const x1 = @min(bounds.lrx, edge(self.scissor_lrx, true));
    const y1 = @min(bounds.lry, edge(self.scissor_lry, true) - 1);
    const bpp: u32 = if (area.wide) 4 else 2;
    const over = blends(self.modes);
    // Copy mode ignores the combiner and writes the texel. The exact modulate word keeps its own scale in `rectPixel`.
    const plain_texel = area.copies or !self.combine_set;
    const exact = self.combine == combine_mod and self.prim_set;
    const mixer = Mixer.of(self);
    var combiner = Combiner.of(self);
    combiner.setShade(wideOf(rectShade(self)));
    // The color depends on the texel alone, and neighbors often share one.
    var last: ?u32 = null;
    var color: Color = undefined;
    var y = @max(bounds.uly, edge(self.scissor_uly, false), 0);
    while (y <= y1) : (y += 1) {
        const row_at = @as(u64, self.color_addr) + @as(u64, @intCast(y)) * self.color_width * bpp;
        var x = x0;
        while (x <= x1) : (x += 1) {
            if (!nearer(self, x, y, rdram)) continue;
            const across: i32 = if (area.flip) y - bounds.uly else x - bounds.ulx;
            const down: i32 = if (area.flip) x - bounds.ulx else y - bounds.uly;
            const ss = area.s.at(shiftTexel((area.s_raw + across * area.s_step) >> 10, tile.shift_s));
            const tt = area.t.at(shiftTexel((area.t_raw + down * area.t_step) >> 10, tile.shift_t));
            const texel = texelAt(self, tile, ss, tt) orelse continue;
            const key: u32 = @bitCast([4]u8{ texel.r, texel.g, texel.b, texel.a });
            if (last != key) {
                last = key;
                color = wideOf(texel);
                if (!plain_texel) {
                    if (exact) {
                        color = wideOf(rectPixel(self, &mixer, texel));
                    } else {
                        combiner.setTexel(color);
                        combiner.setTexel1(color);
                        color = combiner.mix();
                    }
                }
            }
            if (area.drops_clear and color[3] == 0) continue;
            const at = row_at + @as(u64, @intCast(x)) * bpp;
            if (at + bpp > rdram.len) break;
            if (area.wide) {
                writeRgb(self.modes, narrowOf(color), rdram, @intCast(at), true);
            } else writeColor(color, over, rdram[@intCast(at)..][0..2]);
        }
    }
}

fn sext16(value: u16) i32 {
    if (value & 0x8000 != 0) return @as(i32, value) - 0x10000;
    return value;
}

fn taken(self: *const Rdp, tile: Tile, s: i32, t: i32) ?Rgb {
    // Copy rectangles have no mask in this path; tileIndex still forces clamp when mask is 0.
    const ss = tileIndex(s, tile.sl, tile.sh, 0, false, tile.clamp_s) orelse return null;
    const tt = tileIndex(t, tile.tl, tile.th, 0, false, tile.clamp_t) orelse return null;
    return decodeTexel(self, tile, ss, tt);
}

fn decodeTexel(self: *const Rdp, tile: Tile, ss: i32, tt: i32) ?Rgb {
    return texelAt(self, tile, ss, tt);
}

/// Inline so a caller that knows the format keeps only that decoder.
inline fn texelAt(self: *const Rdp, tile: Tile, ss: i32, tt: i32) ?Rgb {
    if (tile.format == 0 and tile.size == 2) {
        const pix = fetch16(&self.tmem, tile, ss, tt) orelse return null;
        return rgba16(pix);
    }
    if (tile.format == 2 and tile.size == 1) {
        const at = byteAt(tile, ss, tt) orelse return null;
        const index: u32 = self.tmem[at];
        if (index >= self.tlut_len) return null;
        const off = 2048 + index * 2;
        if (off + 2 > self.tmem.len) return null;
        const pix = std.mem.readInt(u16, self.tmem[off..][0..2], .big);
        return .{
            .r = expand5(@truncate(pix >> 11)),
            .g = expand5(@truncate(pix >> 6)),
            .b = expand5(@truncate(pix >> 1)),
            .a = if (pix & 1 == 0) 0 else 255,
        };
    }
    if (tile.format == 4 and tile.size == 1) {
        const at = byteAt(tile, ss, tt) orelse return null;
        const value = self.tmem[at];
        // Intensity is also the alpha. A force-blended I8 glyph otherwise keeps the pixel behind it.
        return .{ .r = value, .g = value, .b = value, .a = value };
    }
    if (tile.format == 4 and tile.size == 0) {
        if (ss < 0) return null;
        const at = byteAt(tile, @divFloor(ss, 2), tt) orelse return null;
        const byte = self.tmem[at];
        const nib: u8 = if (@mod(ss, 2) == 0) byte >> 4 else byte & 0xF;
        const value = nib << 4 | nib;
        return .{ .r = value, .g = value, .b = value, .a = value };
    }
    if (tile.format == 1) return null;
    if (tile.format == 0 and tile.size == 3) {
        const halves = split32(tile, ss, tt) orelse return null;
        return .{
            .r = self.tmem[halves.rg],
            .g = self.tmem[halves.rg + 1],
            .b = self.tmem[halves.ba],
            .a = self.tmem[halves.ba + 1],
        };
    }
    if (tile.format == 3 and tile.size == 2) {
        const pix = fetch16(&self.tmem, tile, ss, tt) orelse return null;
        const intensity: u8 = @truncate(pix >> 8);
        return .{ .r = intensity, .g = intensity, .b = intensity, .a = @truncate(pix) };
    }
    if (tile.format == 3 and tile.size == 1) {
        const at = byteAt(tile, ss, tt) orelse return null;
        const byte = self.tmem[at];
        const hi: u8 = byte >> 4;
        const lo: u8 = byte & 0xF;
        const intensity = hi * 0x11;
        return .{ .r = intensity, .g = intensity, .b = intensity, .a = lo * 0x11 };
    }
    if (tile.format == 3 and tile.size == 0) {
        if (ss < 0) return null;
        const at = byteAt(tile, @divFloor(ss, 2), tt) orelse return null;
        const byte = self.tmem[at];
        const nib: u8 = if (@mod(ss, 2) == 0) byte >> 4 else byte & 0xF;
        const level: u8 = nib >> 1;
        const intensity = (level << 5) | (level << 2) | (level >> 1);
        return .{ .r = intensity, .g = intensity, .b = intensity, .a = if (nib & 1 == 0) 0 else 255 };
    }
    if (tile.format == 2 and tile.size == 0) {
        if (ss < 0) return null;
        const at = byteAt(tile, @divFloor(ss, 2), tt) orelse return null;
        const byte = self.tmem[at];
        const nib: u32 = if (@mod(ss, 2) == 0) byte >> 4 else byte & 0xF;
        const index = @as(u32, tile.palette) * 16 + nib;
        if (index >= self.tlut_len) return null;
        const off = 2048 + index * 2;
        if (off + 2 > self.tmem.len) return null;
        const pix = std.mem.readInt(u16, self.tmem[off..][0..2], .big);
        return .{
            .r = expand5(@truncate(pix >> 11)),
            .g = expand5(@truncate(pix >> 6)),
            .b = expand5(@truncate(pix >> 1)),
            .a = if (pix & 1 == 0) 0 else 255,
        };
    }
    return null;
}

fn byteAt(tile: Tile, s: i32, t: i32) ?usize {
    if (s < 0 or t < 0) return null;
    if (t > 0 and tile.line == 0) return null;
    const at = tmemOdd(@as(u64, tile.address) * 8 + @as(u64, @intCast(t)) * @as(u64, tile.line) * 8 + @as(u64, @intCast(s)), t);
    if (at + 1 > 4096) return null;
    return @intCast(at);
}

fn acceptedRect(tile: Tile) bool {
    if (tile.shift_s != 0 or tile.shift_t != 0 or tile.mirror_s or tile.mirror_t or tile.mask_s != 0 or tile.mask_t != 0) return false;
    if (tile.format == 0 and tile.size == 2 and tile.palette == 0) return true;
    if (tile.clamp_s or tile.clamp_t or tile.palette != 0 and tile.format != 2) return false;
    if (tile.format == 4 and (tile.size == 0 or tile.size == 1) and tile.palette == 0) return true;
    if (tile.format == 2 and tile.size == 0) return true;
    if (tile.format == 3 and tile.size <= 2 and tile.palette == 0) return true;
    if (tile.format == 0 and tile.size == 3 and tile.palette == 0) return true;
    return false;
}

fn texelS(flip: bool, s0: i32, x: i32, y: i32, bounds: Bounds, step: i32) i32 {
    const delta = if (flip) y - bounds.uly else x - bounds.ulx;
    return s0 + delta * step;
}

fn texelT(flip: bool, t0: i32, x: i32, y: i32, bounds: Bounds) i32 {
    return t0 + if (flip) (x - bounds.ulx) else (y - bounds.uly);
}

fn fits(self: *const Rdp, bounds: Bounds, bpp: u32, len: usize) Error!bool {
    // Addresses grow with x and y, so the last visible pixel decides for all of them.
    const x = @min(bounds.lrx, edge(self.scissor_lrx, true));
    const y = @min(bounds.lry, edge(self.scissor_lry, true) - 1);
    if (x < @max(bounds.ulx, edge(self.scissor_ulx, false)) or y < @max(bounds.uly, edge(self.scissor_uly, false))) return true;
    if (dest(self, x, y, bpp, len) == null) return error.Refused;
    return true;
}

/// A line size of 0 keeps the bytes packed. A non-zero line jumps to that stride when `dxt` crosses a row.
fn advanceBlock(ptr: *u64, row: *u64, frac: *u32, stride: u64, dxt: u32, step: u64) void {
    frac.* += dxt;
    if (frac.* < 0x800 or stride == 0) {
        ptr.* += step;
        while (frac.* >= 0x800) : (frac.* -= 0x800) {}
        return;
    }
    while (frac.* >= 0x800) : (frac.* -= 0x800) row.* += stride;
    ptr.* = row.*;
}

fn loadBlock(self: *Rdp, word: u64, rdram: []const u8) Error!void {
    const tile = self.tiles[@as(u3, @truncate(word >> 24))];
    // Load Block SL/TL/SH are 12.0 texel indices. The DRAM span uses the
    // texture image size; the tile supplies TMEM origin and line stride only.
    if (!self.tex_set) return error.Refused;
    const bpp = texelBytes(self.tex_format, self.tex_size) orelse return error.Refused;
    const uls: u32 = corner(word, 44);
    const ult: u32 = corner(word, 32);
    const lrs: u32 = corner(word, 12);
    const dxt: u32 = corner(word, 0);
    if (lrs < uls) return error.Refused;
    const count = lrs - uls + 1;
    if (count > 2048) return error.Refused;
    const start = @as(u64, self.tex_addr) + (@as(u64, ult) * self.tex_width + uls) * bpp;
    const nbytes = @as(u64, count) * bpp;
    if (start + nbytes > rdram.len) return error.Refused;
    if (bpp == 4) {
        try loadBlockSplit(self, tile, @intCast(start), count, dxt, rdram);
        self.tiles[@as(u3, @truncate(word >> 24))].block = dxt != 0;
        return;
    }
    const origin = @as(u64, tile.address) * 8;
    if (dxt == 0) {
        if (origin + nbytes > self.tmem.len) return error.Refused;
        if (origin == 2048 and bpp == 2) self.tlut_len = count;
        const from: usize = @intCast(start);
        const to: usize = @intCast(origin);
        const len: usize = @intCast(nbytes);
        @memcpy(self.tmem[to..][0..len], rdram[from..][0..len]);
        self.tiles[@as(u3, @truncate(word >> 24))].block = false;
        return;
    }
    if (nbytes % 8 != 0) return error.Refused;
    const stride = @as(u64, tile.line) * 8;
    var row = origin;
    var ptr = origin;
    var frac: u32 = 0;
    var done: u64 = 0;
    while (done < nbytes) : (done += 8) {
        if (ptr + 8 > self.tmem.len) return error.Refused;
        advanceBlock(&ptr, &row, &frac, stride, dxt, 8);
    }
    row = origin;
    ptr = origin;
    frac = 0;
    done = 0;
    var src: usize = @intCast(start);
    var acc: u32 = 0;
    while (done < nbytes) : (done += 8) {
        const dest_at: usize = @intCast(ptr);
        if ((acc >> 11) & 1 == 0) {
            @memcpy(self.tmem[dest_at..][0..8], rdram[src..][0..8]);
        } else {
            @memcpy(self.tmem[dest_at..][0..4], rdram[src + 4 ..][0..4]);
            @memcpy(self.tmem[dest_at + 4 ..][0..4], rdram[src..][0..4]);
        }
        src += 8;
        advanceBlock(&ptr, &row, &frac, stride, dxt, 8);
        acc += dxt;
    }
    self.tiles[@as(u3, @truncate(word >> 24))].block = true;
}

/// A 64-bit word holds two 32-bit texels, so it moves each half of texture memory by 4 bytes.
fn loadBlockSplit(self: *Rdp, tile: Tile, from: usize, count: u32, dxt: u32, rdram: []const u8) Error!void {
    if (count * 4 > self.tmem.len) return error.Refused;
    const stride = @as(u64, tile.line) * 8;
    // The first pass only checks, so a refused load writes nothing.
    for ([_]bool{ false, true }) |write| {
        var row = @as(u64, tile.address) * 8;
        var ptr = row;
        var frac: u32 = 0;
        var texel: u32 = 0;
        var acc: u32 = 0;
        while (texel < count) : (texel += 1) {
            const raw = ptr + (texel & 1) * 2;
            const halves = splitAt(tmemOdd(raw, @intCast((acc >> 11) & 1))) orelse return error.Refused;
            if (write) storeSplit(self, halves, rdram[from + texel * 4 ..][0..4]);
            if (texel & 1 == 1) {
                advanceBlock(&ptr, &row, &frac, stride, dxt, 4);
                acc += dxt;
            }
        }
    }
}

fn storeSplit(self: *Rdp, halves: Halves, texel: *const [4]u8) void {
    self.tmem[halves.rg] = texel[0];
    self.tmem[halves.rg + 1] = texel[1];
    self.tmem[halves.ba] = texel[2];
    self.tmem[halves.ba + 1] = texel[3];
}

fn loadTlut(self: *Rdp, word: u64, rdram: []const u8) Error!void {
    if (!self.tex_set or self.tex_format != 0 or self.tex_size != 2) return error.Refused;
    const sl: u32 = corner(word, 44) >> 2;
    const sh: u32 = corner(word, 12) >> 2;
    if (sh < sl) return error.Refused;
    const count = sh - sl + 1;
    if (count == 0 or count > 256) return error.Refused;
    const start = @as(u64, self.tex_addr) + @as(u64, sl) * 2;
    const nbytes = @as(u64, count) * 2;
    if (start + nbytes > rdram.len or 2048 + nbytes > self.tmem.len) return error.Refused;
    const from: usize = @intCast(start);
    const len: usize = @intCast(nbytes);
    @memcpy(self.tmem[2048..][0..len], rdram[from..][0..len]);
    self.tlut_len = count;
}

fn texelBytes(format: u3, size: u2) ?u32 {
    if (format == 0 and size == 2) return 2;
    if (format == 0 and size == 3) return 4;
    if (format == 2 and size == 2) return 2;
    if (format == 2 and size == 1) return 1;
    if (format == 3 and size == 2) return 2;
    if ((format == 3 or format == 4) and size == 1) return 1;
    // I16: 4-bit I/CI/IA tiles load as 16-bit (gDPLoadTextureBlock_4b).
    if (format == 4 and size == 2) return 2;
    return null;
}

fn loadTile(self: *Rdp, word: u64, rdram: []const u8) Error!void {
    const index: u3 = @truncate(word >> 24);
    self.tiles[index].block = false;
    const tile = self.tiles[index];
    // Mask, clamp, and shift describe sampling. They do not change the bytes copied into texture memory.
    if (!self.tex_set or tile.format != self.tex_format or tile.size != self.tex_size) return error.Refused;
    const bpp = texelBytes(self.tex_format, self.tex_size) orelse return error.Refused;
    const uls = corner(word, 44);
    const ult = corner(word, 32);
    const lrs = corner(word, 12);
    const lrt = corner(word, 0);
    // Corners are 10.2. Soft-refuse used to skip the whole load when any
    // low bits were set, so commercial lists left texture memory empty.
    const sl: i32 = @intCast(uls >> 2);
    const tl: i32 = @intCast(ult >> 2);
    const sh: i32 = @intCast(lrs >> 2);
    const th: i32 = @intCast(lrt >> 2);
    if (sh < sl or th < tl) return error.Refused;
    const row_texels: u32 = @intCast(sh - sl + 1);
    const rows: u32 = @intCast(th - tl + 1);
    if (rows > 2048 or row_texels > 2048) return error.Refused;
    if (bpp == 4) return loadSplit(self, tile, sl, tl, sh, th, rdram);
    if (rows > 1 and (tile.line == 0 or @as(u32, tile.line) * 8 < row_texels * bpp)) return error.Refused;
    var t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src = imageBytes(self.tex_addr, self.tex_width, s, t, bpp);
            const dst = tmemOdd(tileBytes(tile, s - sl, t - tl, bpp), t - tl);
            if (src + bpp > rdram.len or dst + bpp > self.tmem.len) return error.Refused;
        }
    }
    t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src: usize = @intCast(imageBytes(self.tex_addr, self.tex_width, s, t, bpp));
            const dst: usize = @intCast(tmemOdd(tileBytes(tile, s - sl, t - tl, bpp), t - tl));
            @memcpy(self.tmem[dst..][0..bpp], rdram[src..][0..bpp]);
        }
    }
}

fn loadSplit(self: *Rdp, tile: Tile, sl: i32, tl: i32, sh: i32, th: i32, rdram: []const u8) Error!void {
    const row_texels: u32 = @intCast(sh - sl + 1);
    const rows: u32 = @intCast(th - tl + 1);
    if (rows > 1 and (tile.line == 0 or @as(u32, tile.line) * 8 < row_texels * 2)) return error.Refused;
    var t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src = imageBytes(self.tex_addr, self.tex_width, s, t, 4);
            if (split32(tile, s - sl, t - tl) == null or src + 4 > rdram.len) return error.Refused;
        }
    }
    t = tl;
    while (t <= th) : (t += 1) {
        var s = sl;
        while (s <= sh) : (s += 1) {
            const src: usize = @intCast(imageBytes(self.tex_addr, self.tex_width, s, t, 4));
            storeSplit(self, split32(tile, s - sl, t - tl).?, rdram[src..][0..4]);
        }
    }
}

fn imageAt(addr: u32, width: u32, s: i32, t: i32) u64 {
    return imageBytes(addr, width, s, t, 2);
}

fn imageBytes(addr: u32, width: u32, s: i32, t: i32, bpp: u32) u64 {
    return @as(u64, addr) + (@as(u64, @intCast(t)) * width + @as(u64, @intCast(s))) * bpp;
}

fn tileBytes(tile: Tile, s: i32, t: i32, bpp: u32) u64 {
    return @as(u64, tile.address) * 8 + @as(u64, @intCast(t)) * @as(u64, tile.line) * 8 + @as(u64, @intCast(s)) * bpp;
}

fn tileAt(tile: Tile, s: i32, t: i32) u64 {
    return tmemOdd(@as(u64, tile.address) * 8 + @as(u64, @intCast(t)) * @as(u64, tile.line) * 8 + @as(u64, @intCast(s)) * 2, t);
}

/// Odd TMEM rows exchange the two 32-bit halves of each 64-bit word so a 2×2 sample hits four banks.
fn tmemOdd(at: u64, t: i32) u64 {
    if (t & 1 != 0) return at ^ 4;
    return at;
}

const Halves = struct { rg: usize, ba: usize };

/// Every 32-bit texel is split. Red and green sit on the tile line, which counts two bytes per texel. Blue and alpha sit in the other half of texture memory, 2048 bytes away.
fn split32(tile: Tile, s: i32, t: i32) ?Halves {
    if (s < 0 or t < 0) return null;
    if (t > 0 and tile.line == 0) return null;
    return splitAt(tileAt(tile, s, t));
}

fn splitAt(rg: u64) ?Halves {
    const ba = rg ^ 0x800;
    if (rg + 2 > 4096 or ba + 2 > 4096) return null;
    return .{ .rg = @intCast(rg), .ba = @intCast(ba) };
}

fn plain(tile: Tile) bool {
    return rectTile(tile) and !tile.clamp_s and !tile.clamp_t;
}

fn rectTile(tile: Tile) bool {
    return tile.format == 0 and tile.size == 2 and tile.palette == 0 and
        !tile.mirror_s and !tile.mirror_t and tile.mask_s == 0 and tile.mask_t == 0 and
        tile.shift_s == 0 and tile.shift_t == 0;
}

fn clamped(coord: i32, lo: u12, hi: u12, clamp: bool) ?i32 {
    if (!clamp) return if (coord < 0) null else coord;
    const start: i32 = @intCast(lo >> 2);
    const end: i32 = @intCast(hi >> 2);
    if (end < start) return null;
    if (coord < start) return start;
    if (coord > end) return end;
    return coord;
}

fn fetch16(tmem: *const [4096]u8, tile: Tile, s: i32, t: i32) ?u16 {
    if (s < 0 or t < 0) return null;
    if (t > 0 and tile.line == 0) return null;
    const at = tileAt(tile, s, t);
    if (at + 2 > tmem.len) return null;
    return std.mem.readInt(u16, tmem[@intCast(at)..][0..2], .big);
}

fn sample(tmem: *const [4096]u8, tile: Tile, s: i32, t: i32) ?u16 {
    const ss = clamped(s, tile.sl, tile.sh, tile.clamp_s) orelse return null;
    const tt = clamped(t, tile.tl, tile.th, tile.clamp_t) orelse return null;
    if (tt > 0 and tile.line == 0) return null;
    const at = tileAt(tile, ss, tt);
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

    var behind = try fresh();
    defer behind.deinit();
    try behind.rdp.writeReg(0x00, 0, behind.rdram, &behind.rsp.dmem, &behind.mi);
    try behind.rdp.writeReg(0x04, 0, behind.rdram, &behind.rsp.dmem, &behind.mi);
    behind.rdp.current = 0x100;
    try behind.rdp.writeReg(0x04, 0x40, behind.rdram, &behind.rsp.dmem, &behind.mi);
    try std.testing.expectEqual(@as(u32, 0x40), behind.rdp.end);
    try std.testing.expectEqual(@as(u32, 0x100), behind.rdp.current);
    try std.testing.expectEqual(@as(usize, 0), behind.rdp.commands.items.len);
    try std.testing.expect(behind.write(.physical, port_base + 0x04, .word, 0x20) == null);
    try std.testing.expect(!behind.cpu.stopped);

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
    var word: [32]u8 = @splat(0);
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
    try std.testing.expectEqual(@as(u32, 1), m.rdp.readReg(0x10));
    try std.testing.expectEqual(@as(u32, 2), m.rdp.readReg(0x10));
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
    // The interrupt waits for the task-done break. Raising it on the command retires the display task early, and the game then waits forever.
    try std.testing.expect(through.rdp.dp_late);
    try std.testing.expect(through.mi.pending & mi_mod.Mi.dp_bit == 0);
    through.rsp.signals = 4;
    through.rsp.pc = 0;
    std.mem.writeInt(u32, through.rsp.imem[0..4], 0x0000000D, .big);
    try std.testing.expectEqual(@as(u32, 1), through.rsp.run(through.rdram, &through.mi, 1));
    try std.testing.expect(!through.rdp.dp_late);
    try std.testing.expect(through.mi.pending & mi_mod.Mi.dp_bit != 0);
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

    // Copy mode ignores the combiner. Super Mario 64 title letters set a combine word and still expect the glyph texel.
    var copy_comb = try fresh();
    defer copy_comb.deinit();
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, copy_comb.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&copy_comb, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000003000,
        combine_env,
        0xFB00000000FF00FF,
        0x2400C00000000000,
        0x0000000010000400,
    });
    var comb_row: [8]vi_mod.Rgba = undefined;
    try show(&copy_comb, 0x1000, 8, 1, false, &comb_row);
    try expectPixel(comb_row[0], 255, 0, 0, 0);
    try expectPixel(comb_row[1], 0, 255, 0, 0);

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

test "a refused rectangle writes nothing and continues" {
    var kept = try fresh();
    defer kept.deinit();
    var triangle: [9]u64 = @splat(0);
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
    try runList(&copied, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C01C00000000,
    });
    try std.testing.expectEqual(@as(u8, 0), copied.rdram[0x1000]);

    var outside = try fresh();
    defer outside.deinit();
    try runList(&outside, 0, &.{
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F10000700400000,
        0x37000000F800F800,
        0x3601C01C00000000,
    });
    try std.testing.expectEqual(@as(u8, 0), outside.rdram[0x1000]);
    try std.testing.expect(!outside.cpu.stopped);

    var wide_copy = try fresh();
    defer wide_copy.deinit();
    try runList(&wide_copy, 0, &.{
        0x2F20000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000003000,
        0x2400C00000000000,
        0x0000000010000400,
    });
    try std.testing.expectEqual(@as(u8, 0), wide_copy.rdram[0x1000]);

    var overrun = try fresh();
    defer overrun.deinit();
    try runList(&overrun, 0, &.{
        0x3D10000300000800,
        0x351003FF00000000,
        0x3300000000007000,
    });
    try std.testing.expectEqual(@as(u8, 0), overrun.rdp.tmem[4088]);
}

const one_cycle_rect = [_]u64{
    0x2F00000000000000,
    0x2D0000000001C004,
    0x3F10000700001000,
    0x3D10000300000800,
    0x3510020000000000,
    0x3300000000003000,
    0x2400C00000000000,
    0x0000000010000400,
};

test "a one-cycle texture rectangle is presented" {
    var m = try fresh();
    defer m.deinit();
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, m.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&m, 0, &one_cycle_rect);
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);
    try expectPixel(row[2], 0, 0, 255, 0);
    try expectPixel(row[3], 255, 255, 255, 255);
    try expectPixel(row[4], 0, 0, 0, 0);

    var again = try fresh();
    defer again.deinit();
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, again.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&again, 0, &one_cycle_rect);
    var second: [8]vi_mod.Rgba = undefined;
    try show(&again, 0x1000, 8, 1, false, &second);
    for (row, second) |left, right| try expectPixel(right, left.r, left.g, left.b, left.a);

    var wide = try fresh();
    defer wide.deinit();
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, wide.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    wide.rdram[0x1000] = 0x5E;
    var stepped = one_cycle_rect;
    stepped[7] = 0x0000000030000400;
    try runList(&wide, 0, &stepped);
    try std.testing.expectEqual(@as(u8, 0x5E), wide.rdram[0x1000]);
    try std.testing.expect(!wide.cpu.stopped);

    // s5.10 step 1.0 (0x400) uses exclusive edges (1-cycle). LRX/LRY are one past the last pixel.
    var unit = try fresh();
    defer unit.deinit();
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, unit.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    var fine = one_cycle_rect;
    fine[6] = 0x2401000400000000;
    fine[7] = 0x0000000004000400;
    try runList(&unit, 0, &fine);
    var fine_row: [8]vi_mod.Rgba = undefined;
    try show(&unit, 0x1000, 8, 1, false, &fine_row);
    try expectPixel(fine_row[0], 255, 0, 0, 0);
    try expectPixel(fine_row[1], 0, 255, 0, 0);
    try expectPixel(fine_row[2], 0, 0, 255, 0);
    try expectPixel(fine_row[3], 255, 255, 255, 255);

    // Cycle type 0 with dtdy -1.0 walks the tile upward. Excitebike title and HUD tiles use that step.
    var flip_fb = try fresh();
    defer flip_fb.deinit();
    const flip_texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (flip_texels, 0..) |texel, index| {
        std.mem.writeInt(u16, flip_fb.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&flip_fb, 0, &.{
        0x2F00000000000000,
        0x2D00000000004008,
        0x3F10000100001000,
        0x3D10000100000800,
        0x3510020000000000,
        0x3400000000004004,
        0x2400800800000000,
        0x000000200400FC00,
    });
    var flip_px: [4]vi_mod.Rgba = undefined;
    try show(&flip_fb, 0x1000, 2, 2, false, &flip_px);
    try expectPixel(flip_px[0], 0, 0, 255, 0);
    try expectPixel(flip_px[1], 255, 255, 255, 255);
    try expectPixel(flip_px[2], 255, 0, 0, 0);
    try expectPixel(flip_px[3], 0, 255, 0, 0);
}

test "a wide perspective divide matches the full product" {
    const numer: i64 = (@as(i64, 1) << 50) + 12345;
    const denom: i64 = (@as(i64, 1) << 20) + 3;
    const full: i128 = @divFloor((@as(i128, numer) << 18), denom);
    try std.testing.expectEqual(@as(i64, @intCast(full)), divFloorShift(numer, 18, denom));
    const trunc: i128 = @divTrunc((@as(i128, numer) << 10), denom);
    try std.testing.expectEqual(@as(i64, @intCast(trunc)), divTruncShift(numer, 10, denom));
    const neg: i128 = @divFloor((@as(i128, -numer) << 18), denom);
    try std.testing.expectEqual(@as(i64, @intCast(neg)), divFloorShift(-numer, 18, denom));
}

test "stepping across a span matches the direct coefficient" {
    const base: i64 = 1000;
    const slope: i64 = -123456;
    const at: i64 = 0x8000;
    var running = along(base, slope, 3, at);
    var x: i32 = 4;
    while (x < 40) : (x += 1) {
        running = satAdd(running, slope);
        try std.testing.expectEqual(along(base, slope, x, at), running);
    }
}

test "a clamped mask stays on the tile" {
    const hi: u12 = 31 << 2;
    try std.testing.expectEqual(@as(?i32, 0), gameCoord(-11, 5, false, true, 0, hi));
    try std.testing.expectEqual(@as(?i32, 22), gameCoord(22, 5, false, true, 0, hi));
    try std.testing.expectEqual(@as(?i32, 21), gameCoord(-11, 5, false, false, 0, hi));
    // Clamp then mask (no mirror): address stays in the mask window.
    const wide: u12 = 63 << 2;
    try std.testing.expectEqual(@as(?i32, 8), gameCoord(40, 5, true, true, 0, wide));
    try std.testing.expectEqual(@as(?i32, 31), gameCoord(100, 5, true, true, 0, wide));
    // Mirror without clamp still wraps inside the mask period.
    try std.testing.expectEqual(@as(?i32, 23), gameCoord(40, 5, true, false, 0, wide));
}

test "a masked tile subtracts its origin before wrapping" {
    // SL 5 texels, mask 5. Absolute wrap of s=4 is 4, and 4-5 misses TMEM. Tile space wraps -1 to 31.
    const sl: u12 = 5 << 2;
    const sh: u12 = 36 << 2;
    try std.testing.expectEqual(@as(?i32, 31), tileIndex(4, sl, sh, 5, false, false));
    try std.testing.expectEqual(@as(?i32, 0), tileIndex(5, sl, sh, 5, false, false));
    try std.testing.expectEqual(@as(?i32, 3), tileIndex(40, sl, sh, 5, false, false));
}

test "clamp repeats the edge texel" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, m.rdram[0x802..][0..2], 0x07C0, .big);
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000001000,
        0x3510020000000200,
        0x3200000000004000,
        0x2400800000000000,
        0x0000000010000400,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);
    try expectPixel(row[2], 0, 255, 0, 0);
    try expectPixel(row[3], 0, 0, 0, 0);

    var wrapped = try fresh();
    defer wrapped.deinit();
    std.mem.writeInt(u16, wrapped.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, wrapped.rdram[0x802..][0..2], 0x07C0, .big);
    try runList(&wrapped, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000001000,
        0x3510020000000010,
        // dsdx 0x400 uses exclusive edges; LRX/LRY sit one past the last painted pixel.
        0x2400C00400000000,
        0x0000000004000400,
    });
    try show(&wrapped, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);
    try expectPixel(row[2], 255, 0, 0, 0);
    try expectPixel(row[3], 0, 0, 0, 0);

    var open = try fresh();
    defer open.deinit();
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, open.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&open, 0, &one_cycle_rect);
    var plain_row: [8]vi_mod.Rgba = undefined;
    try show(&open, 0x1000, 8, 1, false, &plain_row);
    try expectPixel(plain_row[0], 255, 0, 0, 0);
    try expectPixel(plain_row[3], 255, 255, 255, 255);
    try expectPixel(plain_row[4], 0, 0, 0, 0);
}

const textured_triangle = [_]u64{
    0x2F00000000000000,
    0x2D0000000001C020,
    0x3F10000700001000,
    0x3D10000100000800,
    0x3510020000000000,
    0x3400000000004004,
    0x0A80000000080008,
    0x0002000000000000,
    0x0000000000000000,
    0x0002000000000000,
    0x0000000000000000,
    0x0000000000010000,
    0x0000000000000000,
    0x0000000000000000,
    0x0000000000000000,
    0x0000000000010000,
    0,
    0,
};

fn writeTexels(m: *machine_mod.Machine) void {
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        const row_at: usize = if (index < 2) 0 else 1;
        const col: usize = index % 2;
        std.mem.writeInt(u16, m.rdram[0x800 + row_at * 4 + col * 2 ..][0..2], texel, .big);
    }
}

test "a textured triangle is presented" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1080] = 0x5E;
    writeTexels(&m);
    try runList(&m, 0, &textured_triangle);
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[1], 0, 255, 0, 0);
    try expectPixel(pixels[2], 0, 0, 0, 0);
    try expectPixel(pixels[8], 0, 0, 255, 0);
    try expectPixel(pixels[9], 255, 255, 255, 255);
    try expectPixel(pixels[10], 0, 0, 0, 0);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1080]);
    try std.testing.expectEqual(@as(u64, 0), m.cpu.cop0.count);

    var again = try fresh();
    defer again.deinit();
    writeTexels(&again);
    try runList(&again, 0, &textured_triangle);
    var second: [16]vi_mod.Rgba = undefined;
    try show(&again, 0x1000, 8, 2, false, &second);
    for (pixels, second) |left, right| {
        try expectPixel(right, left.r, left.g, left.b, left.a);
    }

    var depth = try fresh();
    defer depth.deinit();
    var depth_list: [17]u64 = @splat(0);
    depth_list[0] = 0x2F00000000000000;
    depth_list[1] = 0x2D0000000001C020;
    depth_list[2] = 0x3F10000700001000;
    depth_list[3] = 0x0B80000000080008;
    try runList(&depth, 0, &depth_list);
    try std.testing.expectEqual(@as(u8, 0), depth.rdram[0x1000]);

    var fraction = try fresh();
    defer fraction.deinit();
    writeTexels(&fraction);
    var fractional = textured_triangle;
    fractional[8] = 1;
    try runList(&fraction, 0, &fractional);
    try std.testing.expectEqual(@as(u8, 0), fraction.rdram[0x1000]);
    try std.testing.expect(!fraction.cpu.stopped);

    var wide = try fresh();
    defer wide.deinit();
    var spans: [16]u64 = @splat(0);
    spans[0] = 0x2F00000000000000;
    spans[1] = 0x2D00000000100004;
    spans[2] = 0x3F10004000001000;
    spans[3] = 0x3510020000000000;
    spans[4] = 0x0A80000000040004;
    spans[5] = 0x0041000000000000;
    spans[7] = 0x0041000000000000;
    spans[9] = 0x0000000000010000;
    try runList(&wide, 0, &spans);
    try std.testing.expectEqual(@as(u8, 0), wide.rdram[0x1000]);
    try std.testing.expect(!wide.cpu.stopped);
}

test "a depth triangle with the top in the low half paints the texels" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1080] = 0x5E;
    writeTexels(&m);
    var list: [20]u64 = undefined;
    @memcpy(list[0..textured_triangle.len], &textured_triangle);
    list[6] = 0x0B80000800080000;
    // s, t, and w are s10.5. w is 1. s grows by one texel per pixel and t by one texel per row.
    list[10] = 0x0000000000200000;
    list[11] = 0x0020000000000000;
    list[12] = 0;
    list[13] = 0;
    list[14] = 0x0000002000000000;
    list[15] = 0;
    list[16] = 0;
    list[17] = 0;
    list[18] = 0;
    list[19] = 0;
    try runList(&m, 0, &list);
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[1], 0, 255, 0, 0);
    try expectPixel(pixels[8], 0, 0, 255, 0);
    try expectPixel(pixels[9], 255, 255, 255, 255);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1080]);

    var again = try fresh();
    defer again.deinit();
    writeTexels(&again);
    try runList(&again, 0, &list);
    var second: [16]vi_mod.Rgba = undefined;
    try show(&again, 0x1000, 8, 2, false, &second);
    for (pixels, second) |left, right| try expectPixel(right, left.r, left.g, left.b, left.a);
}

test "a shaded texture without depth keeps the opaque texel" {
    var m = try fresh();
    defer m.deinit();
    writeTexels(&m);
    var list: [26]u64 = @splat(0);
    @memcpy(list[0..6], textured_triangle[0..6]);
    list[0] = 0x2F00000000000001;
    // Same edges as the depth triangle. Shade, then the texture. No Z bit.
    list[6] = 0x0E80000800080000;
    list[7] = 0x0002000000000000;
    list[9] = 0x0002000000000000;
    list[10] = 0x00FF00FF00FF00FF;
    list[18] = 0x0000000000200000;
    list[19] = 0x0020000000000000;
    list[22] = 0x0000002000000000;
    try runList(&m, 0, &list);
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 0, 0, 0, 0);
    try expectPixel(pixels[1], 0, 0, 0, 0);
    try expectPixel(pixels[8], 0, 0, 0, 0);
    try expectPixel(pixels[9], 255, 255, 255, 255);
}

test "pipe sync and full sync finish before the end write returns" {
    var pipe = try fresh();
    defer pipe.deinit();
    try runList(&pipe, 0, &.{0x37000000F800F800});
    try std.testing.expect(pipe.rdp.status() & (1 << 5) != 0);
    try runList(&pipe, 8, &.{0x2700000000000000});
    try std.testing.expect(pipe.rdp.status() & (1 << 5) == 0);
    try std.testing.expect(pipe.mi.pending & mi_mod.Mi.dp_bit == 0);

    var full = try fresh();
    defer full.deinit();
    try runList(&full, 0, &.{0x2900000000000000});
    try std.testing.expect(full.rdp.status() & (1 << 5) == 0);
    try std.testing.expect(full.mi.pending & mi_mod.Mi.dp_bit != 0);
    try std.testing.expectEqual(@as(u64, 0), full.cpu.cop0.count);
}

const prim_red = [_]u64{
    0x2F00000000000000,
    0x2D0000000001C020,
    0x3F10000700001000,
    0x3A000000FF0000FF,
    0x3601C01C00000000,
};

test "a primitive rectangle matches the red fill and leaves an outside pixel" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1080] = 0x5E;
    try runList(&m, 0, &prim_red);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1080]);

    try runList(&m, 0x40, &.{
        0x3A00000000FF00FF,
        0x3600000000000000,
    });
    try show(&m, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 0, 255, 0, 0);
    try expectPixel(pixels[1], 255, 0, 0, 0);

    var triangle = try fresh();
    defer triangle.deinit();
    triangle.rdram[0x1000] = 0x5E;
    try runList(&triangle, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        0x0800000000000000,
        0,
        0,
        0,
    });
    try std.testing.expectEqual(@as(u8, 0x5E), triangle.rdram[0x1000]);
}

fn paintDepth(m: *machine_mod.Machine, depth: u64, color: u64) !void {
    try runList(m, 0, &.{
        0x2F00000000000030,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3E10000700002000,
        color,
        depth,
        0x3601C01C00000000,
    });
}

test "an address-only depth image is 16-bit and follows the color width" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x3F10013F00001000,
        0x3E00000000000400,
    });
    try std.testing.expect(m.rdp.z_set);
    try std.testing.expect(m.rdp.z_follow_color);
    try std.testing.expectEqual(@as(u2, 2), m.rdp.z_size);
    try std.testing.expectEqual(@as(u32, 320), m.rdp.z_width);
    try std.testing.expectEqual(@as(u32, 0x400), m.rdp.z_addr);
    try runList(&m, 0, &.{0x3F1000EF00002000});
    try std.testing.expectEqual(@as(u32, 240), m.rdp.z_width);
    try std.testing.expectEqual(@as(u32, 0x2000), m.rdp.color_addr);
}

fn fillFar(m: *machine_mod.Machine) void {
    var index: usize = 0;
    while (index < 64) : (index += 1) {
        std.mem.writeInt(u16, m.rdram[0x2000 + index * 2 ..][0..2], 0xFFFF, .big);
    }
}

test "the nearer rectangle remains and an equal depth does not replace it" {
    var far = try fresh();
    defer far.deinit();
    fillFar(&far);
    try paintDepth(&far, 0x2E00000000010000, 0x3A000000FF0000FF);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&far, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u16, 1), std.mem.readInt(u16, far.rdram[0x2000..0x2002], .big));
    try paintDepth(&far, 0x2E00000000020000, 0x3A00000000FF00FF);
    try show(&far, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u16, 1), std.mem.readInt(u16, far.rdram[0x2000..0x2002], .big));

    var near = try fresh();
    defer near.deinit();
    fillFar(&near);
    try paintDepth(&near, 0x2E00000000010000, 0x3A000000FF0000FF);
    try paintDepth(&near, 0x2E00000000000000, 0x3A00000000FF00FF);
    try show(&near, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 0, 255, 0, 0);
    try std.testing.expectEqual(@as(u16, 0), std.mem.readInt(u16, near.rdram[0x2000..0x2002], .big));

    var equal = try fresh();
    defer equal.deinit();
    fillFar(&equal);
    try paintDepth(&equal, 0x2E00000000010000, 0x3A000000FF0000FF);
    try paintDepth(&equal, 0x2E00000000010000, 0x3A00000000FF00FF);
    try show(&equal, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);

    var bare = try fresh();
    defer bare.deinit();
    try runList(&bare, 0, &prim_red);
    try show(&bare, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
}

const green_rect = [_]u64{
    0x2F00000000000000,
    0x2D0000000001C020,
    0x3F10000700001000,
    0x3A00000000FF00FF,
    0x3601C01C00000000,
};

fn blendRed(m: *machine_mod.Machine, rect: u64) !void {
    try runList(m, 0x40, &.{
        0x2F00000000000040,
        0x3A000000FF0000FF,
        rect,
    });
}

test "red blended with green at half is the pinned triple" {
    var first = try fresh();
    defer first.deinit();
    try runList(&first, 0, &green_rect);
    try blendRed(&first, 0x3601C01C00000000);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&first, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 123, 123, 0, 0);

    var second = try fresh();
    defer second.deinit();
    try runList(&second, 0, &green_rect);
    try blendRed(&second, 0x3601C01C00000000);
    var again: [64]vi_mod.Rgba = undefined;
    try show(&second, 0x1000, 8, 8, false, &again);
    for (pixels, again) |left, right| try expectPixel(right, left.r, left.g, left.b, left.a);

    var partial = try fresh();
    defer partial.deinit();
    try runList(&partial, 0, &green_rect);
    try blendRed(&partial, 0x3600000000000000);
    try show(&partial, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 123, 123, 0, 0);
    try expectPixel(pixels[1], 0, 255, 0, 0);

    var unblended = try fresh();
    defer unblended.deinit();
    try runList(&unblended, 0, &prim_red);
    try show(&unblended, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
}

const shade_flat = [_]u64{
    0x2F00000000000000,
    0x2D0000000001C020,
    0x3F10000700001000,
    0x0C80000000080008,
    0x0002000000000000,
    0,
    0x0002000000000000,
    0x00FF000000000000,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
};

test "a constant shade covers its pixels and leaves the next one" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x1004..][0..2], 0x07C0, .big);
    try runList(&m, 0, &shade_flat);
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[1], 255, 0, 0, 0);
    try expectPixel(pixels[2], 0, 255, 0, 0);
    try expectPixel(pixels[8], 255, 0, 0, 0);
    try expectPixel(pixels[9], 255, 0, 0, 0);

    var sloped = shade_flat;
    sloped[13] = 1;
    var refused = try fresh();
    defer refused.deinit();
    refused.rdram[0x1000] = 0x5E;
    try runList(&refused, 0, &sloped);
    try std.testing.expectEqual(@as(u8, 0x5E), refused.rdram[0x1000]);
    try std.testing.expect(!refused.cpu.stopped);
}

test "one edge interpolates red from 255 through 128 to 1" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x1006..][0..2], 0x07C0, .big);
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x0C80000000040004,
        0x0003000000000000,
        0,
        0x0003000000000000,
        0x00FF000000000000,
        0,
        0xFF81000000000000,
        0,
        0,
        0,
        0,
        0,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 132, 0, 0, 0);
    try expectPixel(row[2], 0, 0, 0, 0);
    try expectPixel(row[3], 0, 255, 0, 0);
}

test "eight-bit intensity expands to the byte" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x800] = 0;
    m.rdram[0x801] = 128;
    m.rdram[0x802] = 255;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D88000000000800,
        0x3588000000000000,
        0x3300000000002000,
        0x2400800000000000,
        0x0000000010000400,
    });
    var row: [3]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 3, 1, true, &row);
    try expectPixel(row[0], 0, 0, 0, 0);
    try expectPixel(row[1], 128, 128, 128, 128);
    try expectPixel(row[2], 255, 255, 255, 255);
}

test "a four-bit intensity byte splits into white and black" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x800] = 0xF0;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D88000000000800,
        0x3588000000000000,
        0x3300000000000000,
        0x3580000000000000,
        0x2400400000000000,
        0x0000000010000400,
    });
    var row: [2]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 2, 1, true, &row);
    try expectPixel(row[0], 255, 255, 255, 255);
    try expectPixel(row[1], 0, 0, 0, 0);
}

test "a four-bit index selects a 16-bit table entry" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, m.rdram[0x802..][0..2], 0x07C0, .big);
    m.rdram[0x900] = 0x01;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D10000000000800,
        0x3510010000000000,
        0x330000000000F000,
        0x3D88000000000900,
        0x3588000000000000,
        0x3300000000000000,
        0x3540000000000000,
        0x2400400000000000,
        0x0000000010000400,
    });
    var row: [2]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 2, 1, true, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);

    var past = try fresh();
    defer past.deinit();
    std.mem.writeInt(u16, past.rdram[0x800..][0..2], 0xF800, .big);
    past.rdram[0x900] = 0;
    past.rdram[0x1000] = 0x5E;
    try runList(&past, 0, &.{
        0x3D10000000000800,
        0x3510010000000000,
        0x330000000000F000,
        0x3D88000000000900,
        0x3588000000000000,
        0x3300000000000000,
        0x3540000000100000,
        0x3F18000700001000,
        0x2F00000000000000,
        0x2D0000000001C004,
        0x2400000000000000,
        0x0000000010000400,
    });
    try std.testing.expectEqual(@as(u8, 0x5E), past.rdram[0x1000]);
    try std.testing.expect(!past.cpu.stopped);
}

test "a step of two texels paints every other one" {
    var m = try fresh();
    defer m.deinit();
    const texels = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    for (texels, 0..) |texel, index| {
        std.mem.writeInt(u16, m.rdram[0x800 + index * 2 ..][0..2], texel, .big);
    }
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000300000800,
        0x3510020000000000,
        0x3300000000003000,
        0x2400400000000000,
        0x0000000020000400,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 0, 255, 0);
    try expectPixel(row[2], 0, 0, 0, 0);
}

test "environment green replaces the rectangle and primitive red still matches" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        combine_env,
        0xFB00000000FF00FF,
        0x3601C01C00000000,
    });
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 0, 255, 0, 0);

    var prim = try fresh();
    defer prim.deinit();
    try runList(&prim, 0, &prim_red);
    try show(&prim, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
}

test "alpha mux 6 multiplies by the primitive lod fraction" {
    var machine = Rdp{ .allocator = std.testing.allocator };
    machine.combine_set = true;
    machine.modes = @as(u64, 1) << 52;
    machine.prim_lod = 0;
    // Cycle 0 alpha is zero. Cycle 1 is texel-1 alpha times the primitive LOD fraction.
    machine.combine = (@as(u64, 0xFC) << 56) | (@as(u64, 7) << 44) | (@as(u64, 7) << 41) | (@as(u64, 7) << 12) | (@as(u64, 7) << 9) | (@as(u64, 2) << 21) | (@as(u64, 6) << 18) | (@as(u64, 7) << 3);
    const texel = Rgb{ .r = 0, .g = 0, .b = 0, .a = 0 };
    const texel1 = Rgb{ .r = 20, .g = 30, .b = 40, .a = 255 };
    const shade = Rgb{ .r = 255, .g = 255, .b = 255, .a = 255 };
    try std.testing.expectEqual(@as(u8, 0), mixedColor(&machine, &.of(&machine), texel, texel1, shade).a);
    machine.prim_lod = 128;
    const faded = mixedColor(&machine, &.of(&machine), texel, texel1, shade).a;
    try std.testing.expect(faded > 120 and faded < 136);
}

test "one cycle multiplies the texel by the shade and shade alone ignores it" {
    var machine = Rdp{ .allocator = std.testing.allocator };
    machine.combine_set = true;
    const texel = Rgb{ .r = 255, .g = 0, .b = 0, .a = 255 };
    const shade = Rgb{ .r = 128, .g = 0, .b = 0, .a = 255 };
    machine.combine = (@as(u64, 0xFC) << 56) | (@as(u64, 1) << 37) | (@as(u64, 4) << 32) | (@as(u64, 15) << 24) | (@as(u64, 7) << 6);
    const mixed = mixedColor(&machine, &.of(&machine), texel, texel, shade);
    try std.testing.expectEqual(@as(u8, 127), mixed.r);
    try std.testing.expectEqual(@as(u8, 0), mixed.g);
    machine.combine = (@as(u64, 0xFC) << 56) | (@as(u64, 15) << 37) | (@as(u64, 31) << 32) | (@as(u64, 15) << 24) | (@as(u64, 4) << 6);
    const blue = Rgb{ .r = 0, .g = 0, .b = 255, .a = 255 };
    const alone = mixedColor(&machine, &.of(&machine), texel, texel, blue);
    try std.testing.expectEqual(@as(u8, 0), alone.r);
    try std.testing.expectEqual(@as(u8, 255), alone.b);
    machine.combine = combine_env;
    machine.env_g = 255;
    const green = mixedColor(&machine, &.of(&machine), texel, texel, shade);
    try std.testing.expectEqual(@as(u8, 0), green.r);
    try std.testing.expectEqual(@as(u8, 255), green.g);
}

test "the red channel is the texel times the primitive, shifted by 8" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x800..][0..2], 0xF800, .big);
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F10000000001000,
        0x3D10000000000800,
        0x3510020000000000,
        0x3300000000000000,
        combine_mod,
        0x3A000000800000FF,
        0x2400000000000000,
        0x0000000010000400,
    });
    var pixel: [1]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 1, 1, false, &pixel);
    try expectPixel(pixel[0], 123, 0, 0, 0);
}

test "alpha compare skips a clear texel and keeps a set one" {
    var clear = try fresh();
    defer clear.deinit();
    std.mem.writeInt(u16, clear.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, clear.rdram[0x1000..][0..2], 0x07C0, .big);
    try runList(&clear, 0, &.{
        0x2F00000000000001,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000000000800,
        0x3510020000000000,
        0x3300000000000000,
        0x2400000000000000,
        0x0000000010000400,
    });
    var pixel: [1]vi_mod.Rgba = undefined;
    try show(&clear, 0x1000, 1, 1, false, &pixel);
    try expectPixel(pixel[0], 0, 255, 0, 0);

    var set = try fresh();
    defer set.deinit();
    std.mem.writeInt(u16, set.rdram[0x800..][0..2], 0xF801, .big);
    std.mem.writeInt(u16, set.rdram[0x1000..][0..2], 0x07C0, .big);
    try runList(&set, 0, &.{
        0x2F00000000000001,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000000000800,
        0x3510020000000000,
        0x3300000000000000,
        0x2400000000000000,
        0x0000000010000400,
    });
    try show(&set, 0x1000, 1, 1, false, &pixel);
    try expectPixel(pixel[0], 255, 0, 0, 255);
}

test "coverage from the texel alpha leaves a clear texel unpainted" {
    var clear = try fresh();
    defer clear.deinit();
    std.mem.writeInt(u16, clear.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, clear.rdram[0x1000..][0..2], 0x07C0, .big);
    try runList(&clear, 0, &.{
        0x2F00000000001000,
        0x2D0000000001C004,
        0x3F10000700001000,
        0x3D10000000000800,
        0x3510020000000000,
        0x3300000000000000,
        0x2400000000000000,
        0x0000000010000400,
    });
    var pixel: [1]vi_mod.Rgba = undefined;
    try show(&clear, 0x1000, 1, 1, false, &pixel);
    try expectPixel(pixel[0], 0, 255, 0, 0);
}

test "shade alpha keeps the texel instead of black" {
    var m = try fresh();
    defer m.deinit();
    m.rdp.modes = 1 << 52;
    // Second cycle: (texel - 0) * shade-alpha + 0.
    m.rdp.combine = (@as(u64, 1) << 37) | (@as(u64, 11) << 32) | (@as(u64, 15) << 24) | (@as(u64, 7) << 6);
    const red = Rgb{ .r = 200, .g = 10, .b = 20, .a = 255 };
    const lit = Rgb{ .r = 255, .g = 255, .b = 255, .a = 255 };
    const kept = mixedColor(&m.rdp, &.of(&m.rdp), red, red, lit);
    try std.testing.expect(kept.r > 190);
    try std.testing.expect(kept.g < 20);
    const unlit = Rgb{ .r = 255, .g = 255, .b = 255, .a = 0 };
    const blank = mixedColor(&m.rdp, &.of(&m.rdp), red, red, unlit);
    try std.testing.expectEqual(@as(u8, 0), blank.r);
}

test "force-blend leaves a clear texel unpainted" {
    const kept = blendOver(@as(u64, 1) << 14, .{ .r = 40, .g = 90, .b = 0, .a = 0 }, .{ .r = 0, .g = 255, .b = 0, .a = 255 });
    try std.testing.expectEqual(@as(u8, 0), kept.r);
    try std.testing.expectEqual(@as(u8, 255), kept.g);
    try std.testing.expect(rejectsClear(@as(u64, 1) << 13, 0, true));
    try std.testing.expect(!rejectsClear(0, 0, true));
}

test "a primitive fill keeps painting when combine is not environment" {
    // Paper Mario speech-box backs set G_CC_PRIMITIVE then FillRectangle. Refusing that
    // combine left the rectangle empty under the CI4 bubble.
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        // Non-environment combine word (modulate-shaped); prim supplies the color.
        combine_mod,
        0x3A000000FF0000FF,
        0x3601C01C00000000,
    });
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
}

test "a multi-row color-index tile loads as eight-bit then samples as four-bit" {
    // gDPLoadTextureTile_4b: texture image and load tile are CI 8-bit; render tile is CI 4-bit.
    var m = try fresh();
    defer m.deinit();
    // Two rows, eight CI4 texels: nibbles packed as 0x01 0x23 0x45 0x67 / 0x89 0xAB 0xCD 0xEF.
    @memcpy(m.rdram[0x800..][0..8], &[_]u8{ 0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF });
    std.mem.writeInt(u16, m.rdram[0x900..][0..2], 0xF800, .big); // index 0 red
    std.mem.writeInt(u16, m.rdram[0x902..][0..2], 0x07C0, .big); // index 1 green
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        // TLUT (RGBA16)
        0x3D10000000000900,
        0x3000000000004000,
        // Load as CI8, width 4 (eight 4-bit texels → four bytes per row), two rows.
        0x3D48000300000800,
        0x3548020000000000,
        // Macro corners: (uls/lrs)<<1 in 10.2 → 0 and 14 for eight CI4; t 0..1 → lrt field 4.
        0x340000000000E004,
        // Render tile: CI4, line 1, clamp, mask 3.
        0x354002000008C230,
        0x320000000001C004,
        // Exclusive 8 by 2 texrect (1-cycle step 1.0).
        0x2402000800000000,
        0x0000000004000400,
    });
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[1], 0, 255, 0, 0);
    try std.testing.expectEqual(@as(u8, 0x01), m.rdp.tmem[0]);
    // The second CI4 row is odd, so its 32-bit halves sit swapped in TMEM.
    try std.testing.expectEqual(@as(u8, 0x89), m.rdp.tmem[12]);
}

test "a half-alpha texel blends with the pixel behind it" {
    const over = blendOver(0x00400000, .{ .r = 255, .g = 0, .b = 0, .a = 128 }, .{ .r = 0, .g = 255, .b = 0, .a = 255 });
    try std.testing.expectEqual(@as(u8, 128), over.r);
    try std.testing.expectEqual(@as(u8, 127), over.g);
    const kept = blendOver(0, .{ .r = 255, .g = 0, .b = 0, .a = 128 }, .{ .r = 0, .g = 255, .b = 0, .a = 255 });
    try std.testing.expectEqual(@as(u8, 255), kept.r);

    var m = try fresh();
    defer m.deinit();
    m.rdram[0x800] = 0xFF;
    m.rdram[0x801] = 0x80;
    m.rdram[0x1000] = 0;
    m.rdram[0x1001] = 255;
    m.rdram[0x1002] = 0;
    m.rdram[0x1003] = 255;
    try runList(&m, 0, &.{
        0x2F00000000400000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D70000000000800,
        0x3570000000000000,
        0x3300000000000000,
        0x2400000000000000,
        0x0000000010000400,
    });
    var pixel: [1]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 1, 1, true, &pixel);
    try expectPixel(pixel[0], 128, 255, 128, 128);
}

test "a 32-bit load splits after the tile was set on the previous image width" {
    var m = try fresh();
    defer m.deinit();
    // Four RGBA32 texels. Line 1 holds four 16-bit halves, which is this image width.
    const texels = [_]u8{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB, 0xCC, 0x01, 0x02, 0x03, 0x04 };
    @memcpy(m.rdram[0x800..][0..texels.len], &texels);
    m.rdp.tex_width = 1;
    storeTile(&m.rdp, 0x3518020000000000);
    m.rdp.tex_set = true;
    m.rdp.tex_format = 0;
    m.rdp.tex_size = 3;
    m.rdp.tex_width = 4;
    m.rdp.tex_addr = 0x800;
    // Load tile s 0..3, t 0. Corners are 10.2.
    try loadTile(&m.rdp, 0x340000000000C000, m.rdram);
    const last = decodeTexel(&m.rdp, m.rdp.tiles[0], 3, 0) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(@as(u8, 0x01), last.r);
    try std.testing.expectEqual(@as(u8, 0x02), last.g);
    try std.testing.expectEqual(@as(u8, 0x03), last.b);
    try std.testing.expectEqual(@as(u8, 0x04), last.a);
    try std.testing.expectEqual(@as(u8, 0x01), m.rdp.tmem[6]);
    try std.testing.expectEqual(@as(u8, 0x03), m.rdp.tmem[0x800 + 6]);
}

/// Eight texels, each byte its own value.
fn countBytes(m: *machine_mod.Machine) void {
    for (m.rdram[0x800..][0..32], 0..) |*byte, index| byte.* = @intCast(index + 1);
}

fn expectCounted(m: *machine_mod.Machine, tile: Tile) !void {
    for (0..8) |index| {
        const texel = decodeTexel(&m.rdp, tile, @intCast(index % 4), @intCast(index / 4)) orelse return error.TestUnexpectedResult;
        const first: u8 = @intCast(index * 4 + 1);
        try std.testing.expectEqual(Rgb{ .r = first, .g = first + 1, .b = first + 2, .a = first + 3 }, texel);
    }
}

test "a 32-bit draw tile set before the image reads what the load tile wrote" {
    var m = try fresh();
    defer m.deinit();
    countBytes(&m);
    // OoT's title logo sets both tiles while the image is still the previous texture, then loads through tile 7 and draws tile 0.
    try runList(&m, 0, &.{
        0x3D10000700000000,
        0x3518020007080200,
        0x3518020000080200,
        0x320000000000C004,
        0x3D18000300000800,
        0x340000000700C004,
    });
    try expectCounted(&m, m.rdp.tiles[0]);
}

test "a 32-bit block load reads back through the draw tile" {
    var m = try fresh();
    defer m.deinit();
    countBytes(&m);
    // The block macro sets an image width of 1 and a load line of 0. A row is two 64-bit words, so dxt is 0x400.
    try runList(&m, 0, &.{
        0x3D18000000000800,
        0x3518000007000000,
        0x3300000007007400,
        0x3518020000080200,
        0x320000000000C004,
    });
    try expectCounted(&m, m.rdp.tiles[0]);
}

test "load tile copies an intensity-alpha byte" {
    var m = try fresh();
    defer m.deinit();
    m.rdp.tex_set = true;
    m.rdp.tex_format = 3;
    m.rdp.tex_size = 1;
    m.rdp.tex_width = 1;
    m.rdp.tex_addr = 0x800;
    m.rdp.tiles[0].format = 3;
    m.rdp.tiles[0].size = 1;
    m.rdp.tiles[0].line = 1;
    m.rdram[0x800] = 0xF0;
    try loadTile(&m.rdp, 0, m.rdram);
    try std.testing.expectEqual(@as(u8, 0xF0), m.rdp.tmem[0]);
}

test "a fractional load tile copies the same texels" {
    const block = [_]u16{ 0xF800, 0x07C0, 0x003E, 0xFFFF };
    var aligned = try fresh();
    defer aligned.deinit();
    for (block, 0..) |texel, index| {
        const row_at: usize = if (index < 2) 0 else 1;
        const col: usize = index % 2;
        std.mem.writeInt(u16, aligned.rdram[0x800 + row_at * 4 + col * 2 ..][0..2], texel, .big);
    }
    @memset(aligned.rdp.tmem[0..32], 0x5E);
    try runList(&aligned, 0, &.{
        0x3D10000100000800,
        0x3510020000000000,
        0x3400000000004004,
    });

    var fraction = try fresh();
    defer fraction.deinit();
    @memcpy(fraction.rdram[0x800..0x808], aligned.rdram[0x800..0x808]);
    @memset(fraction.rdp.tmem[0..32], 0x5E);
    try runList(&fraction, 0, &.{
        0x3D10000100000800,
        0x3510020000000000,
        // Same 2 by 2 tile with 10.2 low bits set on every corner.
        0x3400100100005005,
    });
    try std.testing.expectEqualSlices(u8, aligned.rdp.tmem[0..16], fraction.rdp.tmem[0..16]);
    try std.testing.expectEqual(@as(u8, 0x5E), fraction.rdp.tmem[16]);
    try std.testing.expect(!fraction.cpu.stopped);
}

fn shadeDepth(depth: u64) [17]u64 {
    var list: [17]u64 = @splat(0);
    list[0] = 0x2F00000000000030;
    list[1] = shade_flat[1];
    list[2] = shade_flat[2];
    list[3] = 0x3E10000700002000;
    list[4] = depth;
    @memcpy(list[5..], shade_flat[3..]);
    return list;
}

test "a shaded triangle keeps its color against a farther rectangle" {
    var far = try fresh();
    defer far.deinit();
    fillFar(&far);
    try runList(&far, 0, &shadeDepth(0x2E00000000010000));
    try runList(&far, 0x90, &.{
        0x3A00000000FF00FF,
        0x2E00000000020000,
        0x3601C01C00000000,
    });
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&far, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[2], 0, 255, 0, 0);

    var near = try fresh();
    defer near.deinit();
    fillFar(&near);
    try runList(&near, 0, &shadeDepth(0x2E00000000010000));
    try runList(&near, 0x90, &.{
        0x3A00000000FF00FF,
        0x2E00000000000000,
        0x3601C01C00000000,
    });
    try show(&near, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 0, 255, 0, 0);
}

test "two-cycle mode blends at half and an unnamed mode writes nothing" {
    var m = try fresh();
    defer m.deinit();
    var index: usize = 0;
    while (index < 64) : (index += 1) std.mem.writeInt(u16, m.rdram[0x1000 + index * 2 ..][0..2], 0x07C0, .big);
    try runList(&m, 0x200, &.{
        0x2F10000000000040,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        0x3601C01C00000000,
    });
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 123, 123, 0, 0);

    var unnamed = try fresh();
    defer unnamed.deinit();
    unnamed.rdram[0x1000] = 0x5E;
    try runList(&unnamed, 0, &.{
        0x2F10000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        0x3601C01C00000000,
    });
    try std.testing.expectEqual(@as(u8, 0x5E), unnamed.rdram[0x1000]);
    try std.testing.expect(!unnamed.cpu.stopped);
}

test "sync load leaves the fill rectangle and does not raise the DP bit" {
    var m = try fresh();
    defer m.deinit();
    var list: [6]u64 = undefined;
    list[0] = 0x2600000000000000;
    @memcpy(list[1..], &red_fill);
    try runList(&m, 0, &list);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit == 0);
    try runList(&m, 0x30, &.{0x2900000000000000});
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit != 0);
}

test "load block copies four intensity bytes and refuses a load that does not fit" {
    var m = try fresh();
    defer m.deinit();
    const bytes = [_]u8{ 1, 2, 3, 4 };
    @memcpy(m.rdram[0x800..0x804], &bytes);
    try runList(&m, 0, &.{
        0x3D88000000000800,
        0x3588000000000000,
        0x3300000000003000,
    });
    try std.testing.expectEqualSlices(u8, &bytes, m.rdp.tmem[0..4]);

    var tight = try fresh();
    defer tight.deinit();
    @memcpy(tight.rdram[0x800..0x809], &[_]u8{ 9, 9, 9, 9, 9, 9, 9, 9, 9 });
    try runList(&tight, 0, &.{
        0x3D88000000000800,
        0x358801FF00000000,
        0x3300000000008000,
    });
    try std.testing.expectEqual(@as(u8, 0), tight.rdp.tmem[4088]);
}

test "a no-op then the fill rectangle matches and the DP bit stays clear" {
    var m = try fresh();
    defer m.deinit();
    var list: [6]u64 = undefined;
    list[0] = 0;
    @memcpy(list[1..], &red_fill);
    try runList(&m, 0, &list);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit == 0);
    try std.testing.expect(!m.cpu.stopped);
}

test "sync tile clears busy and leaves the fill rectangle" {
    var m = try fresh();
    defer m.deinit();
    var list: [6]u64 = undefined;
    @memcpy(list[0..5], &red_fill);
    list[5] = 0x2800000000000000;
    try runList(&m, 0, &list);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expect(!m.rdp.pipe_busy);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit == 0);
}

test "fog color is stored and the primitive rectangle stays red" {
    var m = try fresh();
    defer m.deinit();
    var list: [6]u64 = undefined;
    @memcpy(list[0..3], prim_red[0..3]);
    list[3] = 0x3800000000112233;
    list[4] = prim_red[3];
    list[5] = prim_red[4];
    try runList(&m, 0, &list);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u8, 0x11), m.rdp.fog_r);
    try std.testing.expectEqual(@as(u8, 0x22), m.rdp.fog_g);
    try std.testing.expectEqual(@as(u8, 0x33), m.rdp.fog_b);
}

test "blend color is stored and the half blend stays the pinned triple" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &green_rect);
    try runList(&m, 0x80, &.{0x3900000000AABBCC});
    try blendRed(&m, 0x3601C01C00000000);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 123, 123, 0, 0);
    try std.testing.expectEqual(@as(u8, 0xAA), m.rdp.blend_r);
    try std.testing.expectEqual(@as(u8, 0xBB), m.rdp.blend_g);
    try std.testing.expectEqual(@as(u8, 0xCC), m.rdp.blend_b);
}

test "key and convert words are stored and the fill stays red" {
    var m = try fresh();
    defer m.deinit();
    var list: [8]u64 = undefined;
    list[0] = 0x2A11223344556677;
    list[1] = 0x2B0000000000ABCD;
    list[2] = 0x2C00000000112233;
    @memcpy(list[3..], &red_fill);
    try runList(&m, 0, &list);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try std.testing.expectEqual(@as(u64, 0x2A11223344556677), m.rdp.key_gb);
    try std.testing.expectEqual(@as(u64, 0x2B0000000000ABCD), m.rdp.key_r);
    try std.testing.expectEqual(@as(u64, 0x2C00000000112233), m.rdp.convert);
}

test "a shared edge with different fractions leaves no hole" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // Left triangle. yh is 0.25 and the right edge is x = 4 + y, stored at y = 0.
        0x0900000800080001,
        0,
        0x0004000000010000,
        0,
        0,
        0,
        0x3A00000000FF00FF,
        // Right triangle. yh is 0.75 and the same edge is stored at y = 0.
        0x0980000800080003,
        0,
        0x0004000000010000,
        0x0008000000000000,
        0,
        0,
    });
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    var x: usize = 0;
    while (x < 4) : (x += 1) try expectPixel(pixels[x], 255, 0, 0, 255);
    while (x < 8) : (x += 1) try expectPixel(pixels[x], 0, 255, 0, 255);
    x = 8;
    while (x < 13) : (x += 1) try expectPixel(pixels[x], 255, 0, 0, 255);
    while (x < 16) : (x += 1) try expectPixel(pixels[x], 0, 255, 0, 255);
}

test "a fractional bottom edge keeps its scanline" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // yh = 0, ym = 0.5, yl = 0.5. The row contains the bottom edge.
        0x0980000200020000,
        0,
        0,
        0x0002000000000000,
        0,
        0,
    });
    var rows: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &rows);
    try expectPixel(rows[0], 255, 0, 0, 255);
    try expectPixel(rows[1], 255, 0, 0, 255);
    try expectPixel(rows[8], 0, 0, 0, 0);
    try expectPixel(rows[9], 0, 0, 0, 0);

    var whole = try fresh();
    defer whole.deinit();
    try runList(&whole, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A00000000FF00FF,
        // Lower triangle owns y = 1. Its edge at the middle vertex is the one used from there down.
        0x0980000800040004,
        0x0002000000000000,
        0,
        0x0002000000000000,
        0,
        0,
        0x3A000000FF0000FF,
        // Upper triangle ends on the integer y = 1. That row stays the lower color.
        0x0980000400020000,
        0,
        0,
        0x0002000000000000,
        0,
        0,
    });
    try show(&whole, 0x1000, 8, 2, false, &rows);
    try expectPixel(rows[0], 255, 0, 0, 255);
    try expectPixel(rows[1], 255, 0, 0, 255);
    try expectPixel(rows[8], 0, 255, 0, 255);
    try expectPixel(rows[9], 0, 255, 0, 255);
}

test "half a texel sits halfway to the next one" {
    const pos = projectFixed(1 << 20, 1, false);
    try std.testing.expectEqual(@as(i32, 0), pos.i);
    try std.testing.expectEqual(@as(u8, 128), pos.f);
    const whole = projectFixed(1 << 21, 1, false);
    try std.testing.expectEqual(@as(i32, 1), whole.i);
    try std.testing.expectEqual(@as(u8, 0), whole.f);
}

test "a wide flat triangle fills every pixel of its rows" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // Left edge at 0, right edge at 6, from y = 0 to y = 6.
        0x0980001800180000,
        0,
        0,
        0x0006000000000000,
        0,
        0,
    });
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    var holes: u32 = 0;
    for (0..6) |y| {
        for (0..6) |x| {
            const p = pixels[y * 8 + x];
            if (p.r != 255 or p.g != 0 or p.b != 0) holes += 1;
        }
    }
    try std.testing.expectEqual(@as(u32, 0), holes);
}

test "a sloping edge covers the pixels it crosses on that row" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // Left edge fixed at 0. Right edge starts at 2 and moves to 5 across this row.
        0x0980000400040000,
        0,
        0,
        0x0002000000040000,
        0,
        0,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[0], 255, 0, 0, 255);
    try expectPixel(row[1], 255, 0, 0, 255);
    try expectPixel(row[2], 255, 0, 0, 255);
    try expectPixel(row[3], 255, 0, 0, 255);
    try expectPixel(row[4], 255, 0, 0, 255);
    try expectPixel(row[5], 0, 0, 0, 0);
}

test "a nearly flat edge keeps the color ramp past the first subpixel row" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        // Left edge fixed at 0. Right edge is at 2, 4, 6, and 8 on the four subpixel rows.
        0x0D80000400040000,
        0,
        0,
        0x0002000000080000,
        // Red gains 32 a pixel.
        0x00000000000000FF,
        0x0020000000000000,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    for (row, 0..) |pixel, x| {
        const red: u5 = @intCast(x * 4);
        try expectPixel(pixel, expand5(red), 0, 0, 255);
    }
}

test "a fractional top measures its edges from the top of the row" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // The left edge is x = 1 at the top of the row and gains 4 a row, so it is at x = 4 when the triangle starts at y = 0.75.
        0x0980000400040003,
        0,
        0x0001000000040000,
        0x0006000000000000,
        0,
        0,
    });
    var row: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &row);
    try expectPixel(row[1], 0, 0, 0, 0);
    try expectPixel(row[4], 255, 0, 0, 255);
    try expectPixel(row[5], 255, 0, 0, 255);
    try expectPixel(row[6], 0, 0, 0, 0);
}

test "a middle vertex inside a row is covered and crossed edges are not" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // Left edge at 0. The right edge moves out from 2 to 4 at y = 0.5, then back in.
        0x0980000400020000,
        0x00040000FFF80000,
        0,
        0x0002000000080000,
        0,
        0,
        // Second row: the left edge starts at 6 and passes the right edge at 7 before the row ends.
        0x0980000800080004,
        0,
        0x0006000000080000,
        0x0007000000000000,
        0,
        0,
    });
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    for (0..4) |x| try expectPixel(pixels[x], 255, 0, 0, 255);
    try expectPixel(pixels[4], 0, 0, 0, 0);
    try expectPixel(pixels[13], 0, 0, 0, 0);
    try expectPixel(pixels[14], 255, 0, 0, 255);
    try expectPixel(pixels[15], 0, 0, 0, 0);
}

test "a filtered 16-bit sample reads odd rows with their halves exchanged" {
    var m = try fresh();
    defer m.deinit();
    const tile = Tile{ .format = 0, .size = 2, .line = 1, .sh = 3 << 2, .th = 3 << 2, .clamp_s = true, .clamp_t = true };
    for (0..16) |i| std.mem.writeInt(u16, m.rdp.tmem[i * 2 ..][0..2], @intCast(i << 11 | 1), .big);
    const sampler = Sampler.of(tile);
    try std.testing.expect(sampler.direct);
    for (0..4) |t| for (0..4) |s| {
        const got = sampler.filter(&m.rdp, .{ .i = @intCast(s), .f = 0 }, .{ .i = @intCast(t), .f = 0 }, 2).?;
        const want = texelAt(&m.rdp, tile, @intCast(s), @intCast(t)).?;
        try std.testing.expectEqual(wideOf(want), got);
    };
}

test "a half-pixel gap between two edges is filled" {
    var m = try fresh();
    defer m.deinit();
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3A000000FF0000FF,
        // Right edge at 4.25. The center rule stops before pixel 4.
        0x0900000800080000,
        0,
        0x0004400000000000,
        0,
        0,
        0,
        0x3A00000000FF00FF,
        // Left edge at 4.75. The center rule starts at pixel 5.
        0x0980000800080000,
        0,
        0x0004C00000000000,
        0x0008000000000000,
        0,
        0,
    });
    var pixels: [8]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 1, false, &pixels);
    try expectPixel(pixels[3], 255, 0, 0, 255);
    try expectPixel(pixels[4], 0, 255, 0, 255);
    try expectPixel(pixels[5], 0, 255, 0, 255);
}

test "a texel just left of the tile repeats the edge" {
    var m = try fresh();
    defer m.deinit();
    writeTexels(&m);
    var list: [20]u64 = undefined;
    @memcpy(list[0..textured_triangle.len], &textured_triangle);
    list[6] = 0x0B80000800080000;
    list[10] = 0xFFE0000000200000;
    list[11] = 0x0020000000000000;
    list[12] = 0;
    list[13] = 0;
    list[14] = 0x0000002000000000;
    list[15] = 0;
    list[16] = 0;
    list[17] = 0;
    list[18] = 0;
    list[19] = 0;
    try runList(&m, 0, &list);
    var pixels: [16]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 2, false, &pixels);
    try expectPixel(pixels[0], 255, 0, 0, 0);
    try expectPixel(pixels[1], 255, 0, 0, 0);
}

test "screen depth keeps its order above the fraction" {
    try std.testing.expect(depthBits(0x10000) < depthBits(0x18000));
    try std.testing.expectEqual(depthBits(0x10000), depthBits(0x10010));
    try std.testing.expectEqual(@as(u16, 0xFFFF), depthBits(-1));
}

test "a pixel on the same surface stays and a farther one does not" {
    try std.testing.expect(depthPasses(0, 10, 10, 1));
    try std.testing.expect(depthPasses(0, 9, 10, 1));
    try std.testing.expect(!depthPasses(0, 14, 10, 1));
    try std.testing.expect(!depthPasses(2, 10, 10, 1));
    // A sliver behind the surface stays hidden however steep it is.
    try std.testing.expect(!depthPasses(0, 64510, 64350, 161));
    try std.testing.expect(!depthPasses(1, 64510, 64350, 161));
    // Cleared depth takes the farthest pixel.
    try std.testing.expect(depthPasses(0, 0xFFFF, 0xFFFC, 1));
    try std.testing.expect(depthPasses(3, 10, 10, 1));
    try std.testing.expect(depthPasses(3, 14, 10, 4));
    try std.testing.expect(!depthPasses(3, 15, 10, 4));
    try std.testing.expectEqual(@as(u16, 1), dzBand(0, 0));
    try std.testing.expectEqual(@as(u16, 3), dzBand(3 << 15, 1 << 15));
}

test "a steep sliver takes its depth from inside its edges" {
    // The span is 4.5 to 5, and depth climbs 100 a pixel from 1000 at the left edge.
    const top = Reach{ .left = 0x48000, .right = 0x50000, .major = 0x48000, .k = 0 };
    try std.testing.expectEqual(@as(i64, 1000), top.depth(1000, 100, 0, 4));
    try std.testing.expectEqual(@as(i64, 1050), top.depth(1000, 100, 0, 5));
    try std.testing.expectEqual(@as(i64, 1050), top.depth(1000, 100, 0, 6));
    // Two subpixels down, the depth on the edge has moved by half of its step.
    const low = Reach{ .left = 0x38000, .right = 0x40000, .major = 0x38000, .k = 2 };
    try std.testing.expectEqual(@as(i64, 1020), low.depth(1000, 100, 40, 3));
}

test "a triangle that slopes away still fills its row" {
    var m = try fresh();
    defer m.deinit();
    fillFar(&m);
    try runList(&m, 0, &.{
        0x2F00000000000030,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x3E10000700002000,
        0x3A000000FF0000FF,
        0x0980001000100000,
        0,
        0,
        0x0006000000000000,
        0x0100000000100000,
        0,
    });
    var pixels: [32]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 4, false, &pixels);
    for (0..6) |x| try expectPixel(pixels[x], 255, 0, 0, 255);
}

test "a color-index block load copies the indexed bytes" {
    var m = try fresh();
    defer m.deinit();
    m.rdp.tex_set = true;
    m.rdp.tex_format = 2;
    m.rdp.tex_size = 2;
    m.rdp.tex_addr = 0x800;
    m.rdp.tiles[0].format = 2;
    m.rdp.tiles[0].size = 2;
    m.rdram[0x800] = 0xAB;
    m.rdram[0x801] = 0xCD;
    try loadBlock(&m.rdp, 0, m.rdram);
    try std.testing.expectEqual(@as(u8, 0xAB), m.rdp.tmem[0]);
    try std.testing.expectEqual(@as(u8, 0xCD), m.rdp.tmem[1]);

    m.rdp.tex_size = 1;
    m.rdp.tiles[0].size = 1;
    m.rdram[0x800] = 0x11;
    m.rdram[0x801] = 0x22;
    try loadBlock(&m.rdp, @as(u64, 1) << 12, m.rdram);
    try std.testing.expectEqual(@as(u8, 0x11), m.rdp.tmem[0]);
    try std.testing.expectEqual(@as(u8, 0x22), m.rdp.tmem[1]);
}

test "load block copies intensity-16 without matching the tile format" {
    var m = try fresh();
    defer m.deinit();
    m.rdp.tex_set = true;
    m.rdp.tex_format = 4;
    m.rdp.tex_size = 2;
    m.rdp.tex_width = 1;
    m.rdp.tex_addr = 0x800;
    m.rdram[0x800] = 0xAB;
    m.rdram[0x801] = 0xCD;
    try loadBlock(&m.rdp, 0, m.rdram);
    try std.testing.expectEqual(@as(u8, 0xAB), m.rdp.tmem[0]);
    try std.testing.expectEqual(@as(u8, 0xCD), m.rdp.tmem[1]);
}

test "load tlut paints index 0 red and index 1 green" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u16, m.rdram[0x800..][0..2], 0xF800, .big);
    std.mem.writeInt(u16, m.rdram[0x802..][0..2], 0x07C0, .big);
    m.rdram[0x900] = 0x01;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D10000000000800,
        0x3000000000004000,
        0x3D88000000000900,
        0x3588000000000000,
        0x3300000000000000,
        0x3540000000000000,
        0x2400400000000000,
        0x0000000010000400,
    });
    var row: [2]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 2, 1, true, &row);
    try expectPixel(row[0], 255, 0, 0, 0);
    try expectPixel(row[1], 0, 255, 0, 0);
}

fn paintByte(bytes: []const u8, image: u64, tile: u64, rect: u64) !machine_mod.Machine {
    var m = try fresh();
    errdefer m.deinit();
    @memcpy(m.rdram[0x800..][0..bytes.len], bytes);
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        image,
        tile,
        0x3300000000000000,
        rect,
        0x0000000010000400,
    });
    return m;
}

test "a 16-bit intensity texel keeps its alpha" {
    var m = try paintByte(&.{ 0x80, 0xFF }, 0x3D70000000000800, 0x3570000000000000, 0x2400000000000000);
    defer m.deinit();
    var row: [1]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 1, 1, true, &row);
    try expectPixel(row[0], 128, 128, 128, 255);
    var again = try paintByte(&.{ 0x80, 0xFF }, 0x3D70000000000800, 0x3570000000000000, 0x2400000000000000);
    defer again.deinit();
    var second: [1]vi_mod.Rgba = undefined;
    try show(&again, 0x1000, 1, 1, true, &second);
    try expectPixel(second[0], 128, 128, 128, 255);
}

test "an 8-bit intensity-alpha texel splits the nibbles" {
    var m = try paintByte(&.{0xF0}, 0x3D68000000000800, 0x3568000000000000, 0x2400000000000000);
    defer m.deinit();
    var row: [1]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 1, 1, true, &row);
    try expectPixel(row[0], 255, 255, 255, 0);
}

test "a 4-bit intensity-alpha byte splits into white and black" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x800] = 0xF0;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3D68000000000800,
        0x3568000000000000,
        0x3300000000000000,
        0x3560000000000000,
        0x2400400000000000,
        0x0000000010000400,
    });
    var row: [2]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 2, 1, true, &row);
    try expectPixel(row[0], 255, 255, 255, 255);
    try expectPixel(row[1], 0, 0, 0, 0);
}

test "a 32-bit texel replaces the pixel" {
    var m = try paintByte(&.{ 0x11, 0x22, 0x33, 0x44 }, 0x3D18000000000800, 0x3518000000000000, 0x2400000000000000);
    defer m.deinit();
    var row: [1]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 1, 1, true, &row);
    try expectPixel(row[0], 0x11, 0x22, 0x33, 0x44);
}

test "a yuv tile writes nothing and continues" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1000] = 0x5E;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3530000000000000,
        0x2400000000000000,
        0x0000000010000400,
    });
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1000]);
    try std.testing.expect(!m.cpu.stopped);
}

test "a refused command then the fill rectangle keeps going" {
    var m = try fresh();
    defer m.deinit();
    m.rdram[0x1080] = 0x5E;
    try runList(&m, 0, &.{
        0x2F00000000000000,
        0x2D0000000001C004,
        0x3F18000700001000,
        0x3530000000000000,
        0x2400000000000000,
        0x0000000010000400,
        0x2F30000000000000,
        0x2D0000000001C020,
        0x3F10000700001000,
        0x37000000F800F800,
        0x3601C01C00000000,
        0x2900000000000000,
    });
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdram[0x1080]);
    var pixels: [64]vi_mod.Rgba = undefined;
    try show(&m, 0x1000, 8, 8, false, &pixels);
    for (pixels) |pixel| try expectPixel(pixel, 255, 0, 0, 0);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit != 0);
    try std.testing.expect(!m.cpu.stopped);
}

test "a finished command before a partial rectangle still runs" {
    var m = try fresh();
    defer m.deinit();
    std.mem.writeInt(u64, m.rdram[0..8], 0x2900000000000000, .big);
    std.mem.writeInt(u64, m.rdram[8..16], 0xE400000000000000, .big);
    try m.rdp.writeReg(0x00, 0, m.rdram, &m.rsp.dmem, &m.mi);
    try m.rdp.writeReg(0x04, 16, m.rdram, &m.rsp.dmem, &m.mi);
    try std.testing.expectEqual(@as(usize, 1), m.rdp.commands.items.len);
    try std.testing.expectEqual(@as(u6, 0x29), m.rdp.commands.items[0].op);
    try std.testing.expect(m.mi.pending & mi_mod.Mi.dp_bit != 0);
    try std.testing.expect(!m.cpu.stopped);
    try std.testing.expectEqual(@as(u32, 16), m.rdp.current);
}

test "a block load with a line step skips to the next line" {
    var m = try fresh();
    defer m.deinit();
    for (0..16) |index| m.rdram[0x800 + index] = @intCast(index);
    @memset(m.rdp.tmem[0..32], 0x5E);
    try runList(&m, 0, &.{
        0x3D10000000000800,
        0x3510040000000010,
        0x3300000000007800,
    });
    try std.testing.expectEqualSlices(u8, m.rdram[0x800..0x808], m.rdp.tmem[0..8]);
    try std.testing.expectEqual(@as(u8, 0x5E), m.rdp.tmem[8]);
    // dxt 0x800 steps one line per word, so the second word is an odd row and lands swapped.
    try std.testing.expectEqualSlices(u8, m.rdram[0x80C..0x810], m.rdp.tmem[16..20]);
    try std.testing.expectEqualSlices(u8, m.rdram[0x808..0x80C], m.rdp.tmem[20..24]);
}

test "smooth surfaces join until the pixel is full and then the nearer one wins" {
    const opaque_modes = Smooth.enable | 1 << 6;
    const red: Color = .{ 255, 0, 0, 255 };
    const blue: Color = .{ 0, 0, 255, 255 };
    const edges = Smooth.of(opaque_modes, false, false);
    var pixel = [2]u8{ 0xFF, 0xFF };
    var entry: u8 = coverage_mod.whole;
    // An outline over a whole pixel keeps its full color and records its coverage.
    try std.testing.expect(edges.write(red, 4, true, true, &pixel, &entry));
    try std.testing.expectEqual(@as(u16, 0xF801), std.mem.readInt(u16, &pixel, .big));
    try std.testing.expectEqual(@as(u32, 4), coverage_mod.of(entry, 0xF801));
    // The neighbor across the shared edge fills the other half, even a little behind.
    try std.testing.expect(edges.write(blue, 4, false, true, &pixel, &entry));
    try std.testing.expectEqual(@as(u16, 15 << 11 | 15 << 1 | 1), std.mem.readInt(u16, &pixel, .big));
    try std.testing.expectEqual(coverage_mod.whole, entry);
    // The pixel is full, so a hidden sliver changes nothing.
    try std.testing.expect(!edges.write(red, 1, false, true, &pixel, &entry));
    try std.testing.expectEqual(@as(u16, 15 << 11 | 15 << 1 | 1), std.mem.readInt(u16, &pixel, .big));
}

test "a translucent seam is blended once" {
    // Wrapped coverage, and color only when the pixel fills.
    const edges = Smooth.of(Smooth.enable | 1 << 6 | 1 << 7 | 1 << 8, true, false);
    const half_red: Color = .{ 255, 0, 0, 128 };
    var pixel = [2]u8{ 0x00, 0x01 };
    var entry: u8 = coverage_mod.whole;
    try std.testing.expect(edges.write(half_red, 5, true, true, &pixel, &entry));
    const once = std.mem.readInt(u16, &pixel, .big);
    try std.testing.expectEqual(@as(u16, 16 << 11 | 1), once);
    try std.testing.expect(edges.write(half_red, 3, true, true, &pixel, &entry));
    try std.testing.expectEqual(once, std.mem.readInt(u16, &pixel, .big));
    try std.testing.expectEqual(coverage_mod.whole, entry);
}
