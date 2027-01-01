//! Browser host. The page passes the cartridge and draws the pixels.
//! This file is not part of the library.

const std = @import("std");
const boot_mod = @import("cart/boot.zig");
const cart_mod = @import("cart/cart.zig");
const machine_mod = @import("machine/machine.zig");
const run_mod = @import("machine/run.zig");
const save_mod = @import("cart/save.zig");
const vi_mod = @import("video/vi.zig");

const allocator = std.heap.page_allocator;
const max_cart = cart_mod.default_limit;
const audio_cap = 256 * 1024;
/// Passed by the page for a setting that the cartridge decides.
const auto = std.math.maxInt(u32);
/// The page's own number for 16 Kbit EEPROM. The library tells the two EEPROMs apart by length.
const eeprom16_kind = 4;

const Session = struct {
    machine: machine_mod.Machine,
    cart: []u8,
    rgba: []vi_mod.Rgba,
    audio: []u8,
    save: []u8,
    video: boot_mod.Video,
    width: u32,
    height: u32,
    into_line: u32,
    buttons: u16,
    x: i8,
    y: i8,
};

var session: ?Session = null;
var label_buf: [80]u8 = undefined;
var shown_len: usize = 0;

export fn alloc(len: usize) ?[*]u8 {
    if (len == 0) return null;
    const slice = allocator.alloc(u8, len) catch return null;
    return slice.ptr;
}

export fn dealloc(ptr: [*]u8, len: usize) void {
    if (len == 0) return;
    allocator.free(ptr[0..len]);
}

export fn open_demo() i32 {
    const cart = run_mod.rectangleImage(allocator) catch return 4;
    remember(cart);
    return adopt(cart, 0, 4, 0);
}

/// `identity`, `mib` and `video` may each be `auto`. A save the cartridge is known to use starts blank.
export fn open(ptr: [*]const u8, len: usize, identity: u32, mib: u32, video: u32) i32 {
    const image = cart_mod.restore(allocator, ptr[0..len], max_cart) catch |err| {
        return if (err == error.OutOfMemory) 4 else 2;
    };
    remember(image.bytes);
    const guessed = boot_mod.guess(image.bytes);
    const started = adopt(
        image.bytes,
        if (identity == auto) guessed.identity else identity,
        if (mib == auto) guessed.memory >> 20 else mib,
        if (video == auto) videoId(guessed.video) else video,
    );
    if (started != 0) return started;
    return attachGuessedSave();
}

export fn set_pad(buttons: u32, x: i32, y: i32) void {
    const live = &(session orelse return);
    live.buttons = @truncate(buttons);
    live.x = clampStick(x);
    live.y = clampStick(y);
    applyPad(live);
}

export fn step(budget: u32) i32 {
    const live = &(session orelse return -1);
    shedAudio(live);
    applyPad(live);
    var left = budget;
    while (left > 0) {
        if (live.machine.cpu.stopped) return 0;
        const length = vi_mod.Vi.lineInstructions(live.machine.vi.vsync);
        const room = if (live.machine.vi.vsync == 0) left else @max(length -| live.into_line, 1);
        const ran = live.machine.cpu.burst(&live.machine, @min(left, room));
        left -= ran;
        live.into_line +|= ran;
        if (ran == 0 or live.machine.vi.vsync == 0 or live.into_line < vi_mod.Vi.lineInstructions(live.machine.vi.vsync)) continue;
        live.into_line = 0;
        live.machine.vi.line += 1;
        if (live.machine.vi.vsync != 0 and live.machine.vi.line >= live.machine.vi.vsync) {
            live.machine.vi.line = 0;
            const shown = capture(live);
            live.machine.vi.publish(&live.machine.mi, &live.machine.cpu.cop0);
            return if (shown) 1 else 0;
        }
        live.machine.vi.publish(&live.machine.mi, &live.machine.cpu.cop0);
    }
    return 0;
}

export fn stopped() i32 {
    const live = &(session orelse return 1);
    return if (live.machine.cpu.stopped) 1 else 0;
}

export fn frame_width() u32 {
    const live = &(session orelse return 0);
    return live.width;
}

export fn frame_height() u32 {
    const live = &(session orelse return 0);
    return live.height;
}

export fn frame_ptr() [*]const u8 {
    const live = &(session orelse return @ptrFromInt(1));
    if (live.rgba.len == 0) return @ptrFromInt(1);
    return @ptrCast(live.rgba.ptr);
}

export fn label_ptr() [*]const u8 {
    return &label_buf;
}

export fn label_len() usize {
    return shown_len;
}

export fn audio_used() u32 {
    const live = &(session orelse return 0);
    return @intCast(live.machine.ai.used);
}

export fn audio_ptr() [*]const u8 {
    const live = &(session orelse return @ptrFromInt(1));
    if (live.audio.len == 0) return @ptrFromInt(1);
    return live.audio.ptr;
}

export fn audio_consume(n: u32) void {
    const live = &(session orelse return);
    consumeAudio(live, n);
}

export fn audio_rate() u32 {
    const live = &(session orelse return 44100);
    const period = live.machine.ai.period;
    if (period == 0) return 44100;
    return 48_681_812 / (period + 1);
}

export fn save_size(kind: u32) u32 {
    const live = &(session orelse return 0);
    if (kind > 255) return 0;
    if (kind == eeprom16_kind) return save_mod.eeprom16_len;
    const selected: u8 = if (kind == 0) save_mod.headerByte(live.cart) else @intCast(kind);
    const resolved = save_mod.resolve(selected) catch return 0;
    return @intCast(save_mod.sizeOf(resolved));
}

/// The save kind this cartridge uses, or 0 for none. Kind 4 is 16 Kbit EEPROM.
export fn save_guess() u32 {
    const live = &(session orelse return 0);
    const kind = save_mod.guess(live.cart);
    return if (kind == .eeprom16) eeprom16_kind else save_mod.kindByte(kind);
}

/// 0 is NTSC, 1 is PAL and 2 is MPAL, as in `open`.
export fn video_standard() u32 {
    const live = &(session orelse return 0);
    return videoId(live.video);
}

export fn save_len() u32 {
    const live = &(session orelse return 0);
    return @intCast(live.save.len);
}

export fn save_ptr() [*]u8 {
    const live = &(session orelse return @ptrFromInt(1));
    if (live.save.len == 0) return @ptrFromInt(1);
    return live.save.ptr;
}

export fn attach_save(kind: u32, ptr: [*]const u8, len: usize) i32 {
    const live = &(session orelse return -1);
    if (kind == 255) {
        live.machine.save = .{};
        if (live.save.len > 0) allocator.free(live.save);
        live.save = &.{};
        return 0;
    }
    if (kind > 255) return 1;
    const bytes = allocator.alloc(u8, len) catch return 4;
    if (len > 0) @memcpy(bytes, ptr[0..len]);
    const selected: u8 = if (kind == eeprom16_kind and len == save_mod.eeprom16_len) 1 else @intCast(kind);
    live.machine.attachSave(selected, bytes) catch |err| {
        allocator.free(bytes);
        return if (err == error.UnknownKind) 1 else 2;
    };
    if (live.save.len > 0) allocator.free(live.save);
    live.save = bytes;
    return 0;
}

fn videoId(video: boot_mod.Video) u32 {
    return switch (video) {
        .ntsc => 0,
        .pal => 1,
        .mpal => 2,
    };
}

fn adopt(cart: []u8, identity: u32, mib: u32, video_id: u32) i32 {
    const size: u32 = switch (mib) {
        4 => machine_mod.rdram_4mib,
        8 => machine_mod.rdram_8mib,
        else => {
            allocator.free(cart);
            return 1;
        },
    };
    const video: boot_mod.Video = switch (video_id) {
        1 => .pal,
        2 => .mpal,
        else => .ntsc,
    };
    var machine = machine_mod.Machine.init(allocator, cart, size) catch {
        allocator.free(cart);
        return 4;
    };
    const audio = allocator.alloc(u8, audio_cap) catch {
        machine.deinit();
        allocator.free(cart);
        return 4;
    };
    boot_mod.boot(&machine, cart, identity, video) catch {
        allocator.free(audio);
        machine.deinit();
        allocator.free(cart);
        return 2;
    };
    machine.ai.samples = audio;
    machine.ai.used = 0;
    close();
    session = .{
        .machine = machine,
        .cart = cart,
        .rgba = &.{},
        .audio = audio,
        .save = &.{},
        .video = video,
        .width = 0,
        .height = 0,
        .into_line = 0,
        .buttons = 0,
        .x = 0,
        .y = 0,
    };
    return 0;
}

fn close() void {
    if (session) |*live| {
        live.machine.deinit();
        allocator.free(live.cart);
        if (live.rgba.len > 0) allocator.free(live.rgba);
        if (live.audio.len > 0) allocator.free(live.audio);
        if (live.save.len > 0) allocator.free(live.save);
        session = null;
    }
}

fn applyPad(live: *Session) void {
    live.machine.si.ports[0].present = true;
    live.machine.si.ports[0].buttons = live.buttons;
    live.machine.si.ports[0].x = live.x;
    live.machine.si.ports[0].y = live.y;
}

fn capture(live: *Session) bool {
    const geo = live.machine.vi.geometry() catch return false;
    if (geo.width == 0 or geo.height == 0) return false;
    const count = geo.width * geo.height;
    if (live.rgba.len != count) {
        if (live.rgba.len > 0) allocator.free(live.rgba);
        live.rgba = allocator.alloc(vi_mod.Rgba, count) catch {
            live.rgba = &.{};
            live.width = 0;
            live.height = 0;
            return false;
        };
    }
    _ = live.machine.vi.presentSmooth(live.machine.rdram, live.machine.rdp.coverage, live.rgba) catch return false;
    live.width = geo.width;
    live.height = geo.height;
    return true;
}

fn shedAudio(live: *Session) void {
    const cap = live.machine.ai.samples.len;
    if (cap == 0 or live.machine.ai.used <= cap / 2) return;
    consumeAudio(live, @intCast(live.machine.ai.used / 2));
}

fn consumeAudio(live: *Session, n: u32) void {
    var drop: usize = n;
    if (drop > live.machine.ai.used) drop = live.machine.ai.used;
    drop &= ~@as(usize, 3);
    if (drop == 0) return;
    const used = live.machine.ai.used;
    std.mem.copyForwards(u8, live.machine.ai.samples[0 .. used - drop], live.machine.ai.samples[drop..used]);
    live.machine.ai.used -= drop;
}

fn remember(bytes: []const u8) void {
    shown_len = 0;
    if (bytes.len < 0x40) return;
    var title_end: usize = 0x34;
    while (title_end > 0x20 and (bytes[title_end - 1] == ' ' or bytes[title_end - 1] == 0)) title_end -= 1;
    for (bytes[0x20..title_end]) |byte| {
        if (shown_len + 1 >= label_buf.len) return;
        label_buf[shown_len] = if (byte >= 0x20 and byte < 0x7F) byte else '?';
        shown_len += 1;
    }
    if (shown_len > 0 and shown_len + 1 < label_buf.len) {
        label_buf[shown_len] = ' ';
        shown_len += 1;
    }
    for (bytes[0x3B..0x3F]) |byte| {
        if (shown_len >= label_buf.len) return;
        label_buf[shown_len] = if (byte >= 0x20 and byte < 0x7F) byte else '?';
        shown_len += 1;
    }
}

fn clampStick(value: i32) i8 {
    if (value > 127) return 127;
    if (value < -128) return -128;
    return @intCast(value);
}

fn attachGuessedSave() i32 {
    const live = &(session orelse return -1);
    const kind = save_mod.guess(live.cart);
    if (kind == .none) return 0;
    const len = save_mod.sizeOf(kind);
    const bytes = allocator.alloc(u8, len) catch return 4;
    @memset(bytes, 0xFF);
    live.machine.attachSave(save_mod.kindByte(kind), bytes) catch {
        allocator.free(bytes);
        return 2;
    };
    if (live.save.len > 0) allocator.free(live.save);
    live.save = bytes;
    return 0;
}

test "the demo frame is the red and green rectangle" {
    try std.testing.expectEqual(@as(i32, 0), open_demo());
    try std.testing.expectEqual(@as(i32, 1), step(100_000));
    try std.testing.expectEqual(@as(u32, 8), frame_width());
    try std.testing.expectEqual(@as(u32, 8), frame_height());
    const pixels = frame_ptr();
    try std.testing.expectEqual(@as(u8, 255), pixels[0]);
    try std.testing.expectEqual(@as(u8, 0), pixels[1]);
    try std.testing.expectEqual(@as(u8, 0), pixels[32]);
    try std.testing.expectEqual(@as(u8, 255), pixels[33]);
    try std.testing.expect(shown_len > 0);
}

test "auto takes the video, memory and save kind from the cartridge" {
    const image = try run_mod.rectangleImage(allocator);
    defer allocator.free(image);
    @memcpy(image[0x3B..0x3F], "NMXP");
    try std.testing.expectEqual(@as(i32, 0), open(image.ptr, image.len, auto, auto, auto));
    try std.testing.expectEqual(@as(u32, 1), video_standard());
    try std.testing.expectEqual(machine_mod.rdram_4mib, session.?.machine.size);
    try std.testing.expectEqual(@as(u32, 4), save_guess());
    try std.testing.expectEqual(@as(u32, 2048), save_size(4));
    try std.testing.expectEqual(@as(u32, 2048), save_len());
    try std.testing.expect(session.?.machine.save.kind == .eeprom16);
    const bytes: [2048]u8 = @splat(0xFF);
    try std.testing.expectEqual(@as(i32, 0), attach_save(4, &bytes, bytes.len));
    try std.testing.expect(session.?.machine.save.kind == .eeprom16);
    try std.testing.expectEqual(@as(i32, 1), attach_save(4, &bytes, 512));

    try std.testing.expectEqual(@as(i32, 0), open(image.ptr, image.len, 0, 8, 0));
    try std.testing.expectEqual(@as(u32, 0), video_standard());
    try std.testing.expectEqual(machine_mod.rdram_8mib, session.?.machine.size);
}

test "a pair-swapped cartridge still presents" {
    const image = try run_mod.rectangleImage(allocator);
    defer allocator.free(image);
    var index: usize = 0;
    while (index + 1 < image.len) : (index += 2) std.mem.swap(u8, &image[index], &image[index + 1]);
    try std.testing.expectEqual(@as(i32, 0), open(image.ptr, image.len, 0, 4, 0));
    try std.testing.expectEqual(@as(i32, 1), step(100_000));
    try std.testing.expectEqual(@as(u8, 255), frame_ptr()[0]);
}

test "auto boot uses the cartridge header" {
    const image = try run_mod.rectangleImage(allocator);
    defer allocator.free(image);
    try std.testing.expectEqual(@as(i32, 0), open(image.ptr, image.len, auto, auto, auto));
    try std.testing.expectEqual(@as(i32, 1), step(100_000));
    try std.testing.expectEqual(@as(u32, 8), frame_width());
    try std.testing.expectEqual(@as(u8, 255), frame_ptr()[0]);
    try std.testing.expectEqual(@as(u32, 0), save_len());
}

test "audio bytes can be taken back and a save attaches" {
    try std.testing.expectEqual(@as(i32, 0), open_demo());
    const live = &session.?;
    live.machine.rdram[0] = 0;
    live.machine.rdram[1] = 1;
    live.machine.rdram[2] = 0;
    live.machine.rdram[3] = 2;
    _ = live.machine.ai.write(0x00, 0, live.machine.rdram);
    _ = live.machine.ai.write(0x08, 1, live.machine.rdram);
    try std.testing.expectEqual(@as(i32, 0), aiWrite(live));
    try std.testing.expectEqual(@as(u32, 8), audio_used());
    try std.testing.expectEqual(@as(u8, 1), audio_ptr()[1]);
    audio_consume(8);
    try std.testing.expectEqual(@as(u32, 0), audio_used());

    try std.testing.expectEqual(@as(u32, 512), save_size(1));
    var bytes: [512]u8 = @splat(0xA5);
    try std.testing.expectEqual(@as(i32, 0), attach_save(1, &bytes, bytes.len));
    try std.testing.expectEqual(@as(u32, 512), save_len());
    try std.testing.expectEqual(@as(u8, 0xA5), save_ptr()[0]);
    try std.testing.expectEqual(@as(i32, 2), attach_save(2, &bytes, bytes.len));
}

fn aiWrite(live: *Session) i32 {
    return switch (live.machine.ai.write(0x04, 8, live.machine.rdram)) {
        .ok => 0,
        .absent => 1,
        .denied => 2,
    };
}
