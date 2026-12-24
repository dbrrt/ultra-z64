//! Play cartridge audio on macOS and Linux. The library does not link this.

const std = @import("std");
const builtin = @import("builtin");

/// macOS plays through AudioToolbox. Linux plays through ALSA.
const hosted = builtin.os.tag == .macos or builtin.os.tag == .linux;

const ring_len = 128 * 1024;
const buffer_bytes: u32 = 4096;

const Format = extern struct {
    sample_rate: f64,
    format_id: u32,
    format_flags: u32,
    bytes_per_packet: u32,
    frames_per_packet: u32,
    bytes_per_frame: u32,
    channels: u32,
    bits: u32,
    reserved: u32,
};

const Buffer = extern struct {
    capacity: u32,
    data: [*]u8,
    size: u32,
    user: ?*anyopaque,
    packet_capacity: u32,
    packets: ?*anyopaque,
    packet_count: u32,
};

extern "c" fn AudioQueueNewOutput(
    format: *const Format,
    callback: *const fn (?*anyopaque, ?*anyopaque, *Buffer) callconv(.c) void,
    user: ?*anyopaque,
    loop: ?*anyopaque,
    mode: ?*anyopaque,
    flags: u32,
    out: *?*anyopaque,
) i32;
extern "c" fn AudioQueueAllocateBuffer(queue: *anyopaque, bytes: u32, out: *?*Buffer) i32;
extern "c" fn AudioQueueEnqueueBuffer(queue: *anyopaque, buffer: *Buffer, packets: u32, descriptions: ?*anyopaque) i32;
extern "c" fn AudioQueueStart(queue: *anyopaque, start: ?*anyopaque) i32;
extern "c" fn AudioQueueStop(queue: *anyopaque, immediate: u8) i32;
extern "c" fn AudioQueueDispose(queue: *anyopaque, immediate: u8) i32;

pub const Mode = enum(u8) { stereo, mono, left, right, off };

const State = struct {
    ring: [ring_len]u8 = undefined,
    used: usize = 0,
    /// Samples a second in the ring.
    hz: u32 = 44100,
    /// Silence plays until the ring holds the cushion again.
    holding: bool = true,
    mode: Mode = .stereo,
    queue: ?*anyopaque = null,
    rate: u32 = 0,
};

var state: State = .{};
var gate: std.c.pthread_mutex_t = std.c.PTHREAD_MUTEX_INITIALIZER;

/// The cartridge makes samples exactly as fast as the device plays them, so a ring that ran dry would stay near empty and crackle at every late frame. Three fields of sound absorb one.
const cushion_ms = 50;
/// Sound further behind the picture than this is shortened.
const limit_ms = 200;

fn bytesFor(hz: u32, ms: u32) usize {
    return @as(usize, hz) * ms / 1000 * 4;
}

fn lock() void {
    _ = std.c.pthread_mutex_lock(&gate);
}

fn unlock() void {
    _ = std.c.pthread_mutex_unlock(&gate);
}

pub fn mode() Mode {
    if (!hosted) return .off;
    lock();
    defer unlock();
    return state.mode;
}

pub fn setMode(next: Mode) void {
    if (!hosted) return;
    lock();
    defer unlock();
    state.mode = next;
    if (next == .off) empty();
}

pub fn reset() void {
    if (!hosted) return;
    lock();
    defer unlock();
    empty();
}

fn empty() void {
    state.used = 0;
    state.holding = true;
}

/// `samples` are big-endian 16-bit stereo. `period` is the AI sample period.
pub fn submit(samples: []const u8, period: u32) void {
    if (!hosted or samples.len < 4) return;
    lock();
    const playing = state.mode != .off;
    unlock();
    if (!playing) return;
    const rate = rateOf(period);
    lock();
    state.hz = rate;
    unlock();
    ensure(rate);
    var at: usize = 0;
    while (at + 4 <= samples.len) {
        var chunk: [4096]u8 = undefined;
        var n: usize = @min(chunk.len, samples.len - at);
        n -= n % 4;
        swapPairs(chunk[0..n], samples[at..][0..n]);
        push(chunk[0..n]);
        at += n;
    }
}

fn rateOf(period: u32) u32 {
    if (period == 0) return 44100;
    const rate = 48_681_812 / (period + 1);
    if (rate < 8000 or rate > 96000) return 44100;
    return rate;
}

fn ensure(rate: u32) void {
    if (builtin.os.tag == .linux) return @import("speaker_alsa.zig").ensure(rate, take);
    if (state.queue != null and state.rate == rate) return;
    if (state.queue) |queue| {
        _ = AudioQueueStop(queue, 1);
        _ = AudioQueueDispose(queue, 1);
        state.queue = null;
    }
    var format = Format{
        .sample_rate = @floatFromInt(rate),
        .format_id = 0x6C70636D,
        .format_flags = (1 << 2) | (1 << 3),
        .bytes_per_packet = 4,
        .frames_per_packet = 1,
        .bytes_per_frame = 4,
        .channels = 2,
        .bits = 16,
        .reserved = 0,
    };
    var queue: ?*anyopaque = null;
    if (AudioQueueNewOutput(&format, fill, null, null, null, 0, &queue) != 0) return;
    const live = queue orelse return;
    var primed: u8 = 0;
    while (primed < 3) : (primed += 1) {
        var buffer: ?*Buffer = null;
        if (AudioQueueAllocateBuffer(live, buffer_bytes, &buffer) != 0) break;
        const got = buffer orelse break;
        silence(got);
        if (AudioQueueEnqueueBuffer(live, got, 0, null) != 0) break;
    }
    if (AudioQueueStart(live, null) != 0) {
        _ = AudioQueueDispose(live, 1);
        return;
    }
    state.queue = live;
    state.rate = rate;
}

fn fill(_: ?*anyopaque, queue: ?*anyopaque, buffer: *Buffer) callconv(.c) void {
    const live = queue orelse return;
    const cap: usize = @min(buffer.capacity, buffer_bytes);
    take(buffer.data[0..cap]);
    buffer.size = @intCast(cap);
    _ = AudioQueueEnqueueBuffer(live, buffer, 0, null);
}

/// Move queued samples into `dst`, folded for the chosen mode. A short ring leaves silence at the end and then fills its cushion before it plays again.
fn take(dst: []u8) void {
    lock();
    const playing = state.mode;
    if (state.holding and state.used >= bytesFor(state.hz, cushion_ms)) state.holding = false;
    const n = if (playing != .off and !state.holding) @min(state.used, dst.len) else 0;
    if (n < dst.len) state.holding = true;
    if (n != 0) {
        @memcpy(dst[0..n], state.ring[0..n]);
        const rest = state.used - n;
        if (rest != 0) std.mem.copyForwards(u8, state.ring[0..rest], state.ring[n..][0..rest]);
        state.used = rest;
    }
    unlock();
    if (n < dst.len) @memset(dst[n..], 0);
    if (n >= 4) mix(dst[0..n], playing);
}

fn push(bytes: []const u8) void {
    lock();
    defer unlock();
    if (state.mode == .off or bytes.len == 0) return;
    if (bytes.len >= ring_len) {
        @memcpy(state.ring[0..ring_len], bytes[bytes.len - ring_len ..]);
        state.used = ring_len;
        return;
    }
    if (state.used + bytes.len > ring_len) {
        const drop = state.used + bytes.len - ring_len;
        std.mem.copyForwards(u8, state.ring[0 .. state.used - drop], state.ring[drop..state.used]);
        state.used -= drop;
    }
    @memcpy(state.ring[state.used..][0..bytes.len], bytes);
    state.used += bytes.len;
    if (state.used > bytesFor(state.hz, limit_ms)) {
        const keep = bytesFor(state.hz, 2 * cushion_ms);
        std.mem.copyForwards(u8, state.ring[0..keep], state.ring[state.used - keep .. state.used]);
        state.used = keep;
    }
}

fn silence(buffer: *Buffer) void {
    const n: usize = @min(buffer.capacity, buffer_bytes);
    @memset(buffer.data[0..n], 0);
    buffer.size = @intCast(n);
}

fn mix(bytes: []u8, chosen: Mode) void {
    if (chosen == .stereo or bytes.len < 4) return;
    var i: usize = 0;
    while (i + 4 <= bytes.len) : (i += 4) {
        const left = std.mem.readInt(i16, bytes[i..][0..2], .little);
        const right = std.mem.readInt(i16, bytes[i + 2 ..][0..2], .little);
        const both = sat16(@divTrunc(@as(i32, left) + right, 2));
        const folded: [2]i16 = switch (chosen) {
            .stereo => .{ left, right },
            .mono => .{ both, both },
            .left => .{ left, left },
            .right => .{ right, right },
            .off => .{ 0, 0 },
        };
        std.mem.writeInt(i16, bytes[i..][0..2], folded[0], .little);
        std.mem.writeInt(i16, bytes[i + 2 ..][0..2], folded[1], .little);
    }
}

fn sat16(value: i32) i16 {
    if (value > 32767) return 32767;
    if (value < -32768) return -32768;
    return @intCast(value);
}

fn swapPairs(dst: []u8, src: []const u8) void {
    var i: usize = 0;
    while (i + 1 < src.len) : (i += 2) {
        dst[i] = src[i + 1];
        dst[i + 1] = src[i];
    }
}

test "stereo samples become little endian" {
    const src = [_]u8{ 0x12, 0x34, 0xAB, 0xCD };
    var dst: [4]u8 = undefined;
    swapPairs(&dst, &src);
    try std.testing.expectEqualSlices(u8, &.{ 0x34, 0x12, 0xCD, 0xAB }, &dst);
}

test "a dry ring waits for its cushion and a long one is shortened" {
    const saved = state;
    defer state = saved;
    state = .{ .hz = 32000 };
    const cushion = bytesFor(32000, cushion_ms);
    try std.testing.expectEqual(@as(usize, 6400), cushion);
    const tone: [2048]u8 = @splat(0x11);
    var out: [2048]u8 = undefined;
    // Three chunks are short of the cushion, so nothing plays and nothing is lost.
    for (0..3) |_| push(&tone);
    take(&out);
    try std.testing.expect(std.mem.allEqual(u8, &out, 0));
    try std.testing.expectEqual(@as(usize, 3 * 2048), state.used);
    push(&tone);
    for (0..4) |_| {
        take(&out);
        try std.testing.expect(std.mem.allEqual(u8, &out, 0x11));
    }
    // Dry: the cushion starts over.
    take(&out);
    push(&tone);
    take(&out);
    try std.testing.expect(std.mem.allEqual(u8, &out, 0));
    try std.testing.expectEqual(@as(usize, 2048), state.used);
    for (0..20) |_| push(&tone);
    try std.testing.expect(state.used <= bytesFor(32000, limit_ms));
    try std.testing.expectEqual(@as(usize, 0), state.used % 4);
}

fn pair(left: i16, right: i16) [4]u8 {
    var bytes: [4]u8 = undefined;
    std.mem.writeInt(i16, bytes[0..2], left, .little);
    std.mem.writeInt(i16, bytes[2..4], right, .little);
    return bytes;
}

test "audio modes fold the two channels" {
    var mono = pair(1000, 3000);
    mix(&mono, .mono);
    try std.testing.expectEqual(pair(2000, 2000), mono);
    var loud = pair(30000, 30000);
    mix(&loud, .mono);
    try std.testing.expectEqual(pair(30000, 30000), loud);
    var left = pair(1000, 3000);
    mix(&left, .left);
    try std.testing.expectEqual(pair(1000, 1000), left);
    var right = pair(1000, 3000);
    mix(&right, .right);
    try std.testing.expectEqual(pair(3000, 3000), right);
    var silent = pair(1000, 3000);
    mix(&silent, .off);
    try std.testing.expectEqual(pair(0, 0), silent);
    var stereo = pair(1000, 3000);
    mix(&stereo, .stereo);
    try std.testing.expectEqual(pair(1000, 3000), stereo);
}
