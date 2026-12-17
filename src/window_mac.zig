//! AppKit window for one frame. The command links AppKit. The library does not.

const std = @import("std");

const Id = ?*anyopaque;
const Sel = ?*anyopaque;

extern "c" fn objc_getClass(name: [*:0]const u8) Id;
extern "c" fn sel_registerName(name: [*:0]const u8) Sel;
extern "c" fn objc_msgSend() void;

const NSRect = extern struct { x: f64, y: f64, width: f64, height: f64 };

extern "c" fn CGEventSourceKeyState(state: i32, key: u16) bool;
extern "c" var kCFRunLoopDefaultMode: ?*anyopaque;
extern "c" fn CFRunLoopRunInMode(mode: ?*anyopaque, seconds: f64, return_after_source: u8) i32;

const Pixel = extern struct { r: u8, g: u8, b: u8, a: u8 };

const Session = struct {
    app: Id = null,
    window: Id = null,
    view: Id = null,
    bmp: []u8 = &.{},
    pix_w: u32 = 0,
    pix_h: u32 = 0,
    shown: bool = false,
};

var session: Session = .{};

pub fn alive() bool {
    return session.window != null;
}

pub fn keyDown(code: u16) bool {
    return CGEventSourceKeyState(1, code);
}

/// Copy one framebuffer into the view and draw it. The bitmap stays at the framebuffer size, and the view scales it.
pub fn paint(pixels: []const u8, width: u32, height: u32, win_w: u32, win_h: u32) error{Failed}!void {
    if (width == 0 or height == 0 or pixels.len < width * height * 4) return error.Failed;
    if (session.window == null or session.pix_w != width or session.pix_h != height) {
        try ensure(width, height, win_w, win_h);
    }
    fillBmp(session.bmp, pixels, width, height);
    try showBmp(session.bmp);
    if (!session.shown) {
        _ = msg1(session.window, "makeKeyAndOrderFront:", null);
        _ = msg1u8(session.app, "activateIgnoringOtherApps:", 1);
        session.shown = true;
    }
}

fn ensure(width: u32, height: u32, win_w: u32, win_h: u32) error{Failed}!void {
    if (session.window == null) try openShell(win_w, win_h);
    const stride = (width * 3 + 3) & ~@as(u32, 3);
    const file_size: u32 = 54 + stride * height;
    if (session.bmp.len != 0) std.heap.page_allocator.free(session.bmp);
    const bmp = std.heap.page_allocator.alloc(u8, file_size) catch return error.Failed;
    writeHeader(bmp, width, height, file_size);
    session.bmp = bmp;
    session.pix_w = width;
    session.pix_h = height;
}

fn writeHeader(bmp: []u8, width: u32, height: u32, file_size: u32) void {
    @memset(bmp[0..54], 0);
    bmp[0] = 'B';
    bmp[1] = 'M';
    std.mem.writeInt(u32, bmp[2..6], file_size, .little);
    std.mem.writeInt(u32, bmp[10..14], 54, .little);
    std.mem.writeInt(u32, bmp[14..18], 40, .little);
    std.mem.writeInt(i32, bmp[18..22], @intCast(width), .little);
    std.mem.writeInt(i32, bmp[22..26], @intCast(height), .little);
    std.mem.writeInt(u16, bmp[26..28], 1, .little);
    std.mem.writeInt(u16, bmp[28..30], 24, .little);
}

fn fillBmp(bmp: []u8, pixels: []const u8, width: u32, height: u32) void {
    const src = std.mem.bytesAsSlice(Pixel, pixels);
    const stride = (width * 3 + 3) & ~@as(u32, 3);
    var y: u32 = 0;
    while (y < height) : (y += 1) {
        const row = src[y * width ..][0..width];
        const dst = bmp[54 + @as(usize, height - 1 - y) * stride ..];
        var x: u32 = 0;
        while (x < width) : (x += 1) {
            const at = @as(usize, x) * 3;
            dst[at] = row[x].b;
            dst[at + 1] = row[x].g;
            dst[at + 2] = row[x].r;
        }
    }
}

fn showBmp(bmp: []u8) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", bmp.ptr, bmp.len) orelse return error.Failed;
    const image = msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data) orelse return error.Failed;
    _ = msg1(session.view, "setImage:", image);
    _ = msg0(image, "release");
    drawNow();
}

fn openShell(win_w: u32, win_h: u32) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);
    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(win_w), .height = @floatFromInt(win_h) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra64") orelse return error.Failed;
    _ = msg1(window, "setTitle:", title);
    const view = msgRect(msg0(class("NSImageView"), "alloc"), "initWithFrame:", frame) orelse return error.Failed;
    _ = msg1u64(view, "setImageScaling:", 1);
    _ = msg1u8(view, "setWantsLayer:", 0);
    _ = msg1(window, "setContentView:", view);
    _ = msg0(window, "center");
    _ = msg0(app, "finishLaunching");
    session = .{ .app = app, .window = window, .view = view };
}

pub fn open(bmp: []u8, width: u32, height: u32) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);
    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra64") orelse return error.Failed;
    _ = msg1(window, "setTitle:", title);
    const view = imageView(bmp, frame) orelse return error.Failed;
    _ = msg1(window, "setContentView:", view);
    _ = msg0(window, "center");
    _ = msg1(window, "makeKeyAndOrderFront:", null);
    _ = msg1u8(app, "activateIgnoringOtherApps:", 1);
    _ = msg0(app, "finishLaunching");
    session = .{ .app = app, .window = window, .view = view };
    drawNow();
}

pub fn replace(bmp: []u8) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", bmp.ptr, bmp.len) orelse return error.Failed;
    const image = msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data) orelse return error.Failed;
    _ = msg1(session.view, "setImage:", image);
    _ = msg0(image, "release");
    drawNow();
}

fn drawNow() void {
    if (session.view != null) {
        _ = msg1u8(session.view, "setNeedsDisplay:", 1);
        _ = msg0(session.view, "display");
    }
    if (session.window != null) _ = msg0(session.window, "display");
}

pub fn pump() bool {
    if (session.window == null) return false;
    // Let the window server enqueue the click, then deliver it. The close button hides the window.
    _ = CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, 1);
    drainEvents();
    return msgBool(session.window, "isVisible") != 0;
}

fn drainEvents() void {
    const app = session.app orelse return;
    const past = msg0(class("NSDate"), "distantPast");
    const mode = msgStr(class("NSString"), "stringWithUTF8String:", "kCFRunLoopDefaultMode");
    var left: u8 = 32;
    while (left > 0) : (left -= 1) {
        const event = msgNext(app, std.math.maxInt(u64), past, mode, 1) orelse break;
        _ = msg1(app, "sendEvent:", event);
    }
}

fn imageView(bmp: []u8, frame: NSRect) ?Id {
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", bmp.ptr, bmp.len) orelse return null;
    const image = msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data) orelse return null;
    const view = msgRect(msg0(class("NSImageView"), "alloc"), "initWithFrame:", frame) orelse return null;
    _ = msg1(view, "setImage:", image);
    _ = msg1u64(view, "setImageScaling:", 1);
    _ = msg0(image, "release");
    return view;
}

fn autorelease() Id {
    return msg0(msg0(class("NSAutoreleasePool"), "alloc"), "init");
}

fn drain(pool: Id) void {
    _ = msg0(pool, "drain");
}

pub fn show(bmp: []u8, width: u32, height: u32) error{Failed}!void {
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);

    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra64") orelse return error.Failed;
    _ = msg1(window, "setTitle:", title);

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
