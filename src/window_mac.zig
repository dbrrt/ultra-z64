//! AppKit window for one nearest-neighbor frame. The command links AppKit. The library does not.

const std = @import("std");

const Id = ?*anyopaque;
const Sel = ?*anyopaque;

extern "c" fn objc_getClass(name: [*:0]const u8) Id;
extern "c" fn sel_registerName(name: [*:0]const u8) Sel;
extern "c" fn objc_msgSend() void;

const NSRect = extern struct { x: f64, y: f64, width: f64, height: f64 };

pub fn open(pixels: anytype, width: u32, height: u32) error{Failed}!void {
    const scale = @max(@as(u32, 1), 640 / @max(width, 1));
    const out_w = width * scale;
    const out_h = height * scale;
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);

    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(out_w), .height = @floatFromInt(out_h) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra64") orelse return error.Failed;
    _ = msg1(window, "setTitle:", title);

    const bmp = writeBmp(pixels, width, height, scale) orelse return error.Failed;
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", bmp.ptr, bmp.len) orelse return error.Failed;
    const image = msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data) orelse return error.Failed;
    const view = msgRect(msg0(class("NSImageView"), "alloc"), "initWithFrame:", frame) orelse return error.Failed;
    _ = msg1(view, "setImage:", image);
    _ = msg1u64(view, "setImageScaling:", 1);
    _ = msg1(window, "setContentView:", view);
    _ = msg0(window, "center");
    _ = msg1(window, "makeKeyAndOrderFront:", null);
    _ = msg1u8(app, "activateIgnoringOtherApps:", 1);
    _ = msg0(app, "finishLaunching");

    const until = msg0(class("NSDate"), "distantFuture");
    const mode = msgStr(class("NSString"), "stringWithUTF8String:", "kCFRunLoopDefaultMode");
    while (msgBool(window, "isVisible") != 0) {
        const event = msgNext(app, std.math.maxInt(u64), until, mode, 1);
        if (event) |item| _ = msg1(app, "sendEvent:", item);
    }
}

fn writeBmp(pixels: anytype, width: u32, height: u32, scale: u32) ?[]u8 {
    const out_w = width * scale;
    const out_h = height * scale;
    const row: u32 = out_w * 3;
    const file_size: usize = 54 + @as(usize, row) * out_h;
    const buf = std.heap.page_allocator.alloc(u8, file_size) catch return null;
    @memset(buf, 0);
    buf[0] = 'B';
    buf[1] = 'M';
    std.mem.writeInt(u32, buf[2..6], @intCast(file_size), .little);
    std.mem.writeInt(u32, buf[10..14], 54, .little);
    std.mem.writeInt(u32, buf[14..18], 40, .little);
    std.mem.writeInt(i32, buf[18..22], @intCast(out_w), .little);
    std.mem.writeInt(i32, buf[22..26], @intCast(out_h), .little);
    std.mem.writeInt(u16, buf[26..28], 1, .little);
    std.mem.writeInt(u16, buf[28..30], 24, .little);
    var y: u32 = 0;
    while (y < out_h) : (y += 1) {
        const src_y = y / scale;
        var x: u32 = 0;
        while (x < out_w) : (x += 1) {
            const pixel = pixels[src_y * width + x / scale];
            const dst_y = out_h - 1 - y;
            const at: usize = 54 + @as(usize, dst_y) * row + x * 3;
            buf[at] = pixel.b;
            buf[at + 1] = pixel.g;
            buf[at + 2] = pixel.r;
        }
    }
    return buf;
}

fn class(name: [*:0]const u8) Id {
    return objc_getClass(name);
}

fn selector(name: [*:0]const u8) Sel {
    return sel_registerName(name);
}

fn msg0(recv: Id, name: [*:0]const u8) Id {
    const F = *const fn (Id, Sel) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name));
}

fn msg1(recv: Id, name: [*:0]const u8, arg: Id) Id {
    const F = *const fn (Id, Sel, Id) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), arg);
}

fn msg1u64(recv: Id, name: [*:0]const u8, arg: u64) Id {
    const F = *const fn (Id, Sel, u64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), arg);
}

fn msg1u8(recv: Id, name: [*:0]const u8, arg: u8) u8 {
    const F = *const fn (Id, Sel, u8) callconv(.c) u8;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), arg);
}

fn msgBool(recv: Id, name: [*:0]const u8) u8 {
    const F = *const fn (Id, Sel) callconv(.c) u8;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name));
}

fn msgStr(recv: Id, name: [*:0]const u8, text: [*:0]const u8) Id {
    const F = *const fn (Id, Sel, [*:0]const u8) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), text);
}

fn msgBytes(recv: Id, name: [*:0]const u8, bytes: [*]const u8, len: usize) Id {
    const F = *const fn (Id, Sel, [*]const u8, u64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), bytes, len);
}

fn msgRect(recv: Id, name: [*:0]const u8, rect: NSRect) Id {
    const F = *const fn (Id, Sel, NSRect) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), rect);
}

fn msgRectMask(recv: Id, name: [*:0]const u8, rect: NSRect, style: u64, backing: u64, defer_window: u8) Id {
    const F = *const fn (Id, Sel, NSRect, u64, u64, u8) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), rect, style, backing, defer_window);
}

fn msgNext(recv: Id, mask: u64, until: Id, mode: Id, dequeue: u8) ?Id {
    const F = *const fn (Id, Sel, u64, Id, Id, u8) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector("nextEventMatchingMask:untilDate:inMode:dequeue:"), mask, until, mode, dequeue);
}
