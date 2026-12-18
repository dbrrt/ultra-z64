//! ALSA output for the speaker on Linux. libasound is loaded at run time, and a system without it stays silent.

const std = @import("std");
const dl = @import("../host/dl.zig");

const Api = struct {
    snd_pcm_open: *const fn (*?*anyopaque, [*:0]const u8, c_int, c_int) callconv(.c) c_int,
    snd_pcm_set_params: *const fn (*anyopaque, c_int, c_int, c_uint, c_uint, c_int, c_uint) callconv(.c) c_int,
    snd_pcm_writei: *const fn (*anyopaque, [*]const u8, c_ulong) callconv(.c) c_long,
    snd_pcm_recover: *const fn (*anyopaque, c_int, c_int) callconv(.c) c_int,
    snd_pcm_drop: *const fn (*anyopaque) callconv(.c) c_int,
    snd_pcm_close: *const fn (*anyopaque) callconv(.c) c_int,
};

/// Fills all of `dst` with little-endian 16-bit stereo. It is called on the audio thread.
pub const Source = *const fn (dst: []u8) void;

const playback: c_int = 0;
const s16_le: c_int = 2;
const interleaved: c_int = 3;
const chunk_bytes = 2048;
const latency_us: c_uint = 80_000;

var alsa: ?Api = null;
var looked: bool = false;
var pcm: ?*anyopaque = null;
var thread: std.c.pthread_t = undefined;
var live = std.atomic.Value(bool).init(false);
var source: Source = undefined;
var rate: u32 = 0;

/// Play `from` at `hz`. A rate that already plays is left alone, and so is a rate the device refused.
pub fn ensure(hz: u32, from: Source) void {
    if (rate == hz) return;
    stop();
    rate = hz;
    if (!looked) {
        looked = true;
        alsa = dl.load(Api, "libasound.so.2");
    }
    const api = alsa orelse return;
    var opened: ?*anyopaque = null;
    if (api.snd_pcm_open(&opened, "default", playback, 0) < 0) return;
    const device = opened orelse return;
    if (api.snd_pcm_set_params(device, s16_le, interleaved, 2, hz, 1, latency_us) < 0) {
        _ = api.snd_pcm_close(device);
        return;
    }
    pcm = device;
    source = from;
    live.store(true, .release);
    if (std.c.pthread_create(&thread, null, play, null) != .SUCCESS) {
        live.store(false, .release);
        _ = api.snd_pcm_close(device);
        pcm = null;
    }
}

fn stop() void {
    const api = alsa orelse return;
    const device = pcm orelse return;
    live.store(false, .release);
    _ = std.c.pthread_join(thread, null);
    _ = api.snd_pcm_drop(device);
    _ = api.snd_pcm_close(device);
    pcm = null;
}

/// The device blocks until it has room, so this loop runs at the sample rate.
fn play(_: ?*anyopaque) callconv(.c) ?*anyopaque {
    const api = alsa orelse return null;
    const device = pcm orelse return null;
    var chunk: [chunk_bytes]u8 = undefined;
    const frames: usize = chunk.len / 4;
    while (live.load(.acquire)) {
        source(&chunk);
        var done: usize = 0;
        while (done < frames) {
            const wrote = api.snd_pcm_writei(device, chunk[done * 4 ..].ptr, @intCast(frames - done));
            if (wrote < 0) {
                if (api.snd_pcm_recover(device, @intCast(wrote), 1) < 0) return null;
                continue;
            }
            done += @intCast(wrote);
        }
    }
    return null;
}
