//! AppKit window for one frame. The command links AppKit. The library does not.

const std = @import("std");

const Id = ?*anyopaque;
const Sel = ?*anyopaque;

extern "c" fn objc_getClass(name: [*:0]const u8) Id;
extern "c" fn sel_registerName(name: [*:0]const u8) Sel;
extern "c" fn objc_msgSend() void;
extern "c" fn objc_allocateClassPair(superclass: Id, name: [*:0]const u8, extra: usize) Id;
extern "c" fn objc_registerClassPair(class: Id) void;
extern "c" fn class_addMethod(class: Id, name: Sel, imp: *const anyopaque, types: [*:0]const u8) bool;

const NSRect = extern struct { x: f64, y: f64, width: f64, height: f64 };
const NSSize = extern struct { width: f64, height: f64 };

extern "c" fn CGEventSourceKeyState(state: i32, key: u16) bool;
extern "c" fn CGEventSourceButtonState(state: i32, button: u32) bool;
extern "c" var kCFRunLoopDefaultMode: ?*anyopaque;
extern "c" fn CFRunLoopRunInMode(mode: ?*anyopaque, seconds: f64, return_after_source: u8) i32;
extern "c" fn CGColorSpaceCreateDeviceRGB() ?*anyopaque;
extern "c" fn CGColorSpaceRelease(space: ?*anyopaque) void;
extern "c" fn CGDataProviderCreateWithData(info: ?*anyopaque, data: [*]const u8, size: usize, release: ?*const anyopaque) ?*anyopaque;
extern "c" fn CGDataProviderRelease(provider: ?*anyopaque) void;
extern "c" fn CGImageCreate(
    width: usize,
    height: usize,
    bits_per_component: usize,
    bits_per_pixel: usize,
    bytes_per_row: usize,
    space: ?*anyopaque,
    bitmap_info: u32,
    provider: ?*anyopaque,
    decode: ?*const f64,
    interpolate: u8,
    intent: i32,
) ?*anyopaque;
extern "c" fn CGImageRelease(image: ?*anyopaque) void;

const Pixel = extern struct { r: u8, g: u8, b: u8, a: u8 };

const Session = struct {
    app: Id = null,
    window: Id = null,
    view: Id = null,
    menu: Id = null,
    rgba: []u8 = &.{},
    pix_w: u32 = 0,
    pix_h: u32 = 0,
    shown: bool = false,
    menu_on: bool = false,
    latched: bool = false,
    escape_was: bool = false,
    /// When the frame on screen has had its time, in microseconds.
    due: i64 = 0,
};

var session: Session = .{};
var rom_ready: bool = false;
var rom_path: [1024]u8 = undefined;
var rom_len: usize = 0;
var period_us: i64 = 1_000_000 / 60;

const timespec = extern struct { tv_sec: i64, tv_nsec: i64 };
extern "c" fn clock_gettime(clk_id: c_int, tp: *timespec) c_int;
/// Darwin CLOCK_MONOTONIC.
const clock_monotonic: c_int = 6;

const menu_bar: f64 = 20;

pub fn alive() bool {
    return session.window != null;
}

/// Path chosen from File → Open ROM. The slice is valid until the next choice.
pub fn takeRom() ?[]const u8 {
    if (!rom_ready) return null;
    rom_ready = false;
    return rom_path[0..rom_len];
}

pub fn keyDown(code: u16) bool {
    return CGEventSourceKeyState(1, code);
}

/// Frames a second the cartridge presents. `pump` holds each frame that long.
pub fn setRate(hz: u32) void {
    period_us = @divTrunc(1_000_000, @as(i64, @max(hz, 1)));
}

/// Copy one framebuffer into the view and draw it. The bitmap stays at the framebuffer size, and the view scales it.
pub fn paint(pixels: []const u8, width: u32, height: u32, win_w: u32, win_h: u32) error{Failed}!void {
    if (width == 0 or height == 0 or pixels.len < width * height * 4) return error.Failed;
    if (session.window == null or session.pix_w != width or session.pix_h != height) {
        try ensure(width, height, win_w, win_h);
    }
    fillRgba(session.rgba, pixels);
    try showRgba(session.rgba, width, height);
    if (!session.shown) {
        _ = msg1(session.window, "makeKeyAndOrderFront:", null);
        _ = msg1u8(session.app, "activateIgnoringOtherApps:", 1);
        session.shown = true;
    }
}

fn ensure(width: u32, height: u32, win_w: u32, win_h: u32) error{Failed}!void {
    if (session.window == null) try openShell(win_w, win_h);
    const bytes = @as(usize, width) * height * 4;
    if (session.rgba.len != 0) std.heap.page_allocator.free(session.rgba);
    session.rgba = std.heap.page_allocator.alloc(u8, bytes) catch return error.Failed;
    session.pix_w = width;
    session.pix_h = height;
}

fn fillRgba(dst: []u8, pixels: []const u8) void {
    const src = std.mem.bytesAsSlice(Pixel, pixels);
    const out = std.mem.bytesAsSlice(Pixel, dst);
    for (src, out) |pixel, *slot| {
        slot.* = .{ .r = pixel.r, .g = pixel.g, .b = pixel.b, .a = 255 };
    }
}

fn showRgba(rgba: []u8, width: u32, height: u32) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const space = CGColorSpaceCreateDeviceRGB() orelse return error.Failed;
    defer CGColorSpaceRelease(space);
    const provider = CGDataProviderCreateWithData(null, rgba.ptr, rgba.len, null) orelse return error.Failed;
    defer CGDataProviderRelease(provider);
    // RGBA in memory, alpha already forced solid.
    const cg = CGImageCreate(width, height, 8, 32, @as(usize, width) * 4, space, 3, provider, null, 0, 0) orelse return error.Failed;
    defer CGImageRelease(cg);
    const size = NSSize{ .width = @floatFromInt(width), .height = @floatFromInt(height) };
    const image = msgImage(msg0(class("NSImage"), "alloc"), "initWithCGImage:size:", cg, size) orelse return error.Failed;
    _ = msg1(session.view, "setImage:", image);
    _ = msg0(image, "release");
    drawNow();
}

fn openShell(win_w: u32, win_h: u32) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);
    installAppIcon(app);
    const picture = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(win_w), .height = @floatFromInt(win_h) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", picture, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra-z64") orelse return error.Failed;
    _ = msg1(window, "setTitle:", title);
    const root = msgRect(msg0(class("NSView"), "alloc"), "initWithFrame:", picture) orelse return error.Failed;
    const view = msgRect(msg0(class("NSImageView"), "alloc"), "initWithFrame:", picture) orelse return error.Failed;
    _ = msg1u64(view, "setImageScaling:", 1);
    _ = msg1u8(view, "setWantsLayer:", 0);
    _ = msg1u64(view, "setAutoresizingMask:", 2 | 16);
    _ = msg1(root, "addSubview:", view);
    _ = msg1(window, "setContentView:", root);
    _ = msg0(window, "center");
    _ = msg0(app, "finishLaunching");
    session = .{ .app = app, .window = window, .view = view };
    addMenus(root, picture.width, picture.height);
}

fn addMenus(root: Id, picture_w: f64, picture_h: f64) void {
    const strip = menuStrip(picture_w, picture_h) orelse return;
    const target = menuTarget() orelse return;
    const file = pullDown(NSRect{ .x = 4, .y = 1, .width = 46, .height = 18 }, "File", target, &.{
        .{ .title = "Open ROM…", .action = "openRom:" },
        .{ .title = "Close", .action = "closeWindow:" },
    }) orelse return;
    const settings = pullDown(NSRect{ .x = 50, .y = 1, .width = 78, .height = 18 }, "Settings", target, &.{
        .{ .title = "Audio", .action = "showAudio:" },
        .{ .title = "Controller", .action = "showController:" },
    }) orelse return;
    const help = pullDown(NSRect{ .x = 128, .y = 1, .width = 48, .height = 18 }, "Help", target, &.{
        .{ .title = "About", .action = "showAbout:" },
    }) orelse return;
    _ = msg1(strip, "addSubview:", file);
    _ = msg1(strip, "addSubview:", settings);
    _ = msg1(strip, "addSubview:", help);
    _ = msg1u8(strip, "setHidden:", 1);
    _ = msg1(root, "addSubview:", strip);
    session.menu = strip;
}

fn menuStrip(picture_w: f64, picture_h: f64) ?Id {
    const rect = NSRect{ .x = 0, .y = picture_h - menu_bar, .width = picture_w, .height = menu_bar };
    const strip = msgRect(msg0(class("NSBox"), "alloc"), "initWithFrame:", rect) orelse return null;
    _ = msg1u64(strip, "setBoxType:", 4);
    _ = msg1u64(strip, "setBorderType:", 0);
    _ = msg1u64(strip, "setTitlePosition:", 0);
    msgSize(strip, "setContentViewMargins:", 0, 0);
    const fill = grayColor(0.12, 0.94) orelse return strip;
    _ = msg1(strip, "setFillColor:", fill);
    _ = msg1u64(strip, "setAutoresizingMask:", 2 | 8);
    return strip;
}

fn msgSize(recv: Id, name: [*:0]const u8, width: f64, height: f64) void {
    const F = *const fn (Id, Sel, f64, f64) callconv(.c) void;
    const f: F = @ptrCast(&objc_msgSend);
    f(recv, selector(name), width, height);
}

fn grayColor(white: f64, alpha: f64) ?Id {
    const F = *const fn (Id, Sel, f64, f64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(class("NSColor"), selector("colorWithWhite:alpha:"), white, alpha);
}

const MenuAction = struct { title: [*:0]const u8, action: [*:0]const u8 };

fn pullDown(rect: NSRect, name: [*:0]const u8, target: Id, actions: []const MenuAction) ?Id {
    const button = msgRect(msg0(class("NSPopUpButton"), "alloc"), "initWithFrame:", rect) orelse return null;
    _ = msg1u8(button, "setPullsDown:", 1);
    _ = msg1u8(button, "setBordered:", 0);
    _ = msg1u64(button, "setControlSize:", 1);
    if (msg0(button, "cell")) |cell| _ = msg1u64(cell, "setControlSize:", 1);
    _ = msg1u64(button, "setAutoresizingMask:", 8);
    const font = msgF64(class("NSFont"), "menuBarFontOfSize:", 11);
    if (font != null) _ = msg1(button, "setFont:", font);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", name) orelse return null;
    _ = msg1(button, "addItemWithTitle:", title);
    const menu = msg0(button, "menu") orelse return null;
    if (font != null) _ = msg1(menu, "setFont:", font);
    for (actions) |action| {
        const item = menuItem(menu, action.title, action.action) orelse continue;
        _ = msg1(item, "setTarget:", target);
    }
    return button;
}

fn menuItem(menu: Id, title: [*:0]const u8, action: [*:0]const u8) ?Id {
    const label = msgStr(class("NSString"), "stringWithUTF8String:", title) orelse return null;
    const keys = msgStr(class("NSString"), "stringWithUTF8String:", "") orelse return null;
    const F = *const fn (Id, Sel, Id, Sel, Id) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(menu, selector("addItemWithTitle:action:keyEquivalent:"), label, selector(action), keys);
}

fn menuTarget() ?Id {
    const holder = struct {
        var target: Id = null;
    };
    if (holder.target != null) return holder.target;
    const fresh = objc_allocateClassPair(class("NSObject"), "Ultra64Menu", 0);
    const cls = fresh orelse class("Ultra64Menu");
    if (cls == null) return null;
    if (fresh != null) {
        _ = class_addMethod(cls, selector("openRom:"), @ptrCast(&onOpenRom), "v@:@");
        _ = class_addMethod(cls, selector("closeWindow:"), @ptrCast(&onClose), "v@:@");
        _ = class_addMethod(cls, selector("showAbout:"), @ptrCast(&onAbout), "v@:@");
        _ = class_addMethod(cls, selector("aboutWhatsNew:"), @ptrCast(&onAboutWhatsNew), "v@:@");
        _ = class_addMethod(cls, selector("aboutCopy:"), @ptrCast(&onAboutCopy), "v@:@");
        _ = class_addMethod(cls, selector("windowWillClose:"), @ptrCast(&onAboutClosed), "v@:@");
        _ = class_addMethod(cls, selector("showAudio:"), @ptrCast(&onAudio), "v@:@");
        _ = class_addMethod(cls, selector("pickAudio:"), @ptrCast(&onPickAudio), "v@:@");
        _ = class_addMethod(cls, selector("showController:"), @ptrCast(&onController), "v@:@");
        objc_registerClassPair(cls);
    }
    holder.target = msg0(msg0(cls, "alloc"), "init");
    return holder.target;
}

fn onOpenRom(_: Id, _: Sel, _: Id) callconv(.c) void {
    const held = autorelease();
    defer drain(held);
    const panel = msg0(class("NSOpenPanel"), "openPanel") orelse return;
    _ = msg1u8(panel, "setCanChooseFiles:", 1);
    _ = msg1u8(panel, "setCanChooseDirectories:", 0);
    _ = msg1u8(panel, "setAllowsMultipleSelection:", 0);
    const types = fileTypes() orelse return;
    _ = msg1(panel, "setAllowedFileTypes:", types);
    if (msgI64(panel, "runModal") != 1) return;
    const url = msg0(panel, "URL") orelse return;
    const path = msg0(url, "path") orelse return;
    const text = msgCstr(path, "UTF8String") orelse return;
    const bytes = std.mem.span(text);
    if (bytes.len == 0 or bytes.len > rom_path.len) return;
    @memcpy(rom_path[0..bytes.len], bytes);
    rom_len = bytes.len;
    rom_ready = true;
}

fn onClose(_: Id, _: Sel, _: Id) callconv(.c) void {
    if (session.window) |window| _ = msg0(window, "close");
}

fn onPickAudio(_: Id, _: Sel, sender: Id) callconv(.c) void {
    const host = msg0(sender, "superview") orelse return;
    const views = msg0(host, "subviews") orelse return;
    const count = msgI64(views, "count");
    var index: i64 = 0;
    while (index < count) : (index += 1) {
        const item = msgAt(views, index) orelse continue;
        _ = msg1u64(item, "setState:", if (item == sender) 1 else 0);
    }
}

fn onAudio(_: Id, _: Sel, _: Id) callconv(.c) void {
    const speaker = @import("../audio/speaker.zig");
    const current = speaker.mode();
    const held = autorelease();
    defer drain(held);
    const alert = msg0(msg0(class("NSAlert"), "alloc"), "init") orelse return;
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "Audio") orelse return;
    const body = msgStr(class("NSString"), "stringWithUTF8String:", "Choose how the cartridge audio plays.") orelse return;
    const ok = msgStr(class("NSString"), "stringWithUTF8String:", "OK") orelse return;
    const cancel = msgStr(class("NSString"), "stringWithUTF8String:", "Cancel") orelse return;
    _ = msg1(alert, "setMessageText:", title);
    _ = msg1(alert, "setInformativeText:", body);
    const labels = [_][*:0]const u8{ "Stereo", "Mono", "Left", "Right", "Off" };
    const row: f64 = 22;
    const width: f64 = 220;
    const height = row * @as(f64, @floatFromInt(labels.len));
    const host = msgRect(msg0(class("NSView"), "alloc"), "initWithFrame:", .{ .x = 0, .y = 0, .width = width, .height = height }) orelse return;
    const target = menuTarget() orelse return;
    var buttons: [labels.len]Id = @splat(null);
    for (labels, 0..) |label, index| {
        const y = height - row * @as(f64, @floatFromInt(index + 1));
        const button = msgRect(msg0(class("NSButton"), "alloc"), "initWithFrame:", .{ .x = 0, .y = y, .width = width, .height = row - 2 }) orelse continue;
        _ = msg1u64(button, "setButtonType:", 4);
        const text = msgStr(class("NSString"), "stringWithUTF8String:", label) orelse continue;
        _ = msg1(button, "setTitle:", text);
        msgSel(button, "setAction:", selector("pickAudio:"));
        _ = msg1(button, "setTarget:", target);
        _ = msg1u64(button, "setState:", if (@intFromEnum(current) == index) 1 else 0);
        _ = msg1(host, "addSubview:", button);
        _ = msg0(button, "release");
        buttons[index] = button;
    }
    _ = msg1(alert, "setAccessoryView:", host);
    _ = msg0(host, "release");
    _ = msg1(alert, "addButtonWithTitle:", ok);
    _ = msg1(alert, "addButtonWithTitle:", cancel);
    if (msgI64(alert, "runModal") != 1000) return;
    for (buttons, 0..) |button, index| {
        const picked = button orelse continue;
        if (controlState(picked) != 1) continue;
        speaker.setMode(@enumFromInt(@as(u8, @intCast(index))));
        return;
    }
}

fn onController(_: Id, _: Sel, _: Id) callconv(.c) void {
    inform("Controller", "Arrows are the pad. WASD is the stick. X is A, C is B, Z is Z, Return is Start, Q is L, and E is R. Escape shows the menu.");
}

const logos = @import("logos");

/// Compact About panel, same stack as zestty: icon, name, version, link, copy.
const about_w: f64 = 300;
const about_h: f64 = 352;
const about_pad: f64 = 24;
const about_logo: f64 = 112;
const about_logo_gap: f64 = 16;
const about_title_h: f64 = 34;
const about_btn_h: f64 = 36;
const about_btn_gap: f64 = 16;
const about_version = "0.0.0";
const about_whats_new_url = "https://github.com/dbrrt/zig-ultra64";
var about_panel: Id = null;

/// Dock and Cmd-Tab icon. The PNG is the console character inset on the macOS icon grid.
fn installAppIcon(app: Id) void {
    const image = dockIconImage() orelse return;
    _ = msg1(app, "setApplicationIconImage:", image);
    _ = msg0(image, "release");
}

fn dockIconImage() ?Id {
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", logos.dock.ptr, logos.dock.len) orelse return null;
    return msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data);
}

fn appIconImage() ?Id {
    const data = msgBytes(class("NSData"), "dataWithBytes:length:", logos.icon.ptr, logos.icon.len) orelse return null;
    return msg1(msg0(class("NSImage"), "alloc"), "initWithData:", data);
}

fn onAbout(_: Id, _: Sel, _: Id) callconv(.c) void {
    const held = autorelease();
    defer drain(held);
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return;
    if (about_panel) |panel| {
        _ = msg1u8(app, "activateIgnoringOtherApps:", 1);
        _ = msg1(panel, "makeKeyAndOrderFront:", null);
        return;
    }
    const frame = NSRect{ .x = 0, .y = 0, .width = about_w, .height = about_h };
    const panel = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 1 | 2, 2, 0) orelse return;
    const empty = msgStr(class("NSString"), "stringWithUTF8String:", "") orelse {
        _ = msg0(panel, "release");
        return;
    };
    _ = msg1(panel, "setTitle:", empty);
    _ = msg1u8(panel, "setReleasedWhenClosed:", 1);
    if (menuTarget()) |target| _ = msg1(panel, "setDelegate:", target);
    const content = msg0(panel, "contentView") orelse {
        _ = msg0(panel, "release");
        return;
    };
    const bounds = viewBounds(content);
    const width = bounds.width;
    const height = bounds.height;
    const text_w = width - about_pad * 2;
    const label = msg0(class("NSColor"), "labelColor");
    const muted = msg0(class("NSColor"), "secondaryLabelColor");
    var y: f64 = about_pad;
    if (appIconImage()) |icon| {
        setImageSize(icon, about_logo, about_logo);
        const view = msgRect(msg0(class("NSImageView"), "alloc"), "initWithFrame:", .{
            .x = (width - about_logo) / 2,
            .y = aboutTop(height, y, about_logo),
            .width = about_logo,
            .height = about_logo,
        });
        if (view) |image_view| {
            _ = msg1(image_view, "setImage:", icon);
            _ = msg1u64(image_view, "setImageScaling:", 3);
            _ = msg1u64(image_view, "setImageAlignment:", 0);
            _ = msg1(content, "addSubview:", image_view);
            _ = msg0(image_view, "release");
        }
        _ = msg0(icon, "release");
    }
    y += about_logo + about_logo_gap;
    aboutAddLabel(content, "ultra-z64", .{ .x = about_pad, .y = aboutTop(height, y, about_title_h), .width = text_w, .height = about_title_h }, 26, 0.4, label);
    y += about_title_h + 2;
    aboutAddLabel(content, "Version " ++ about_version, .{ .x = about_pad, .y = aboutTop(height, y, 18), .width = text_w, .height = 18 }, 13, 0.23, label);
    y += 22;
    aboutAddLabel(content, "A Nintendo 64 emulator in pure Zig.", .{ .x = about_pad, .y = aboutTop(height, y, 36), .width = text_w, .height = 36 }, 13, 0.0, muted);
    y += 40;
    if (menuTarget()) |target| {
        if (aboutLink("What's new", .{ .x = about_pad, .y = aboutTop(height, y, 22), .width = text_w, .height = 22 }, target)) |link| {
            _ = msg1(content, "addSubview:", link);
            _ = msg0(link, "release");
        }
        y += 22 + about_btn_gap;
        if (aboutCopyButton(.{ .x = about_pad, .y = aboutTop(height, y, about_btn_h), .width = text_w, .height = about_btn_h }, target)) |copy| {
            _ = msg1(content, "addSubview:", copy);
            _ = msg0(copy, "release");
        }
    }
    about_panel = panel;
    _ = msg0(panel, "center");
    _ = msg1u8(app, "activateIgnoringOtherApps:", 1);
    _ = msg1(panel, "makeKeyAndOrderFront:", null);
}

fn aboutTop(bounds_h: f64, from_top: f64, height: f64) f64 {
    return bounds_h - from_top - height;
}

fn aboutAddLabel(content: Id, text: [*:0]const u8, frame: NSRect, size: f64, weight: f64, color: Id) void {
    const field = aboutLabel(text, frame, size, weight, color) orelse return;
    _ = msg1(content, "addSubview:", field);
    _ = msg0(field, "release");
}

fn aboutLabel(text: [*:0]const u8, frame: NSRect, size: f64, weight: f64, color: Id) ?Id {
    const field = msgRect(msg0(class("NSTextField"), "alloc"), "initWithFrame:", frame) orelse return null;
    const value = msgStr(class("NSString"), "stringWithUTF8String:", text) orelse {
        _ = msg0(field, "release");
        return null;
    };
    _ = msg1(field, "setStringValue:", value);
    _ = msg1u8(field, "setEditable:", 0);
    _ = msg1u8(field, "setBezeled:", 0);
    _ = msg1u8(field, "setDrawsBackground:", 0);
    _ = msg1u8(field, "setSelectable:", 0);
    _ = msg1u64(field, "setAlignment:", 1);
    if (aboutFont(size, weight)) |font| _ = msg1(field, "setFont:", font);
    if (color != null) _ = msg1(field, "setTextColor:", color);
    if (frame.height > 20) {
        _ = msg1u8(field, "setUsesSingleLineMode:", 0);
        if (msg0(field, "cell")) |cell| _ = msg1u8(cell, "setWraps:", 1);
    }
    return field;
}

fn aboutLink(title: [*:0]const u8, frame: NSRect, target: Id) ?Id {
    const button = msgRect(msg0(class("NSButton"), "alloc"), "initWithFrame:", frame) orelse return null;
    const text = msgStr(class("NSString"), "stringWithUTF8String:", title) orelse {
        _ = msg0(button, "release");
        return null;
    };
    _ = msg1(button, "setTitle:", text);
    _ = msg1(button, "setTarget:", target);
    msgSel(button, "setAction:", selector("aboutWhatsNew:"));
    _ = msg1u8(button, "setBordered:", 0);
    _ = msg1u64(button, "setAlignment:", 1);
    if (aboutFont(13, 0.23)) |font| _ = msg1(button, "setFont:", font);
    if (msg0(class("NSColor"), "linkColor")) |blue| _ = msg1(button, "setContentTintColor:", blue);
    return button;
}

fn aboutCopyButton(frame: NSRect, target: Id) ?Id {
    const button = msgRect(msg0(class("NSButton"), "alloc"), "initWithFrame:", frame) orelse return null;
    const text = msgStr(class("NSString"), "stringWithUTF8String:", "Copy Version Info") orelse {
        _ = msg0(button, "release");
        return null;
    };
    _ = msg1(button, "setTitle:", text);
    _ = msg1(button, "setTarget:", target);
    msgSel(button, "setAction:", selector("aboutCopy:"));
    _ = msg1u64(button, "setButtonType:", 7);
    _ = msg1u64(button, "setBezelStyle:", 1);
    if (aboutFont(13, 0.23)) |font| _ = msg1(button, "setFont:", font);
    return button;
}

fn aboutFont(size: f64, weight: f64) Id {
    const F = *const fn (Id, Sel, f64, f64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(class("NSFont"), selector("systemFontOfSize:weight:"), size, weight);
}

fn onAboutWhatsNew(_: Id, _: Sel, _: Id) callconv(.c) void {
    const held = autorelease();
    defer drain(held);
    const workspace = msg0(class("NSWorkspace"), "sharedWorkspace") orelse return;
    const url_text = msgStr(class("NSString"), "stringWithUTF8String:", about_whats_new_url) orelse return;
    const url = msg1(class("NSURL"), "URLWithString:", url_text) orelse return;
    _ = msgBool1(workspace, "openURL:", url);
}

fn onAboutCopy(_: Id, _: Sel, _: Id) callconv(.c) void {
    const held = autorelease();
    defer drain(held);
    const board = msg0(class("NSPasteboard"), "generalPasteboard") orelse return;
    _ = msgI64(board, "clearContents");
    const text = msgStr(class("NSString"), "stringWithUTF8String:", "ultra-z64 " ++ about_version) orelse return;
    const kind = msgStr(class("NSString"), "stringWithUTF8String:", "public.utf8-plain-text") orelse return;
    _ = msg2(board, "setString:forType:", text, kind);
}

fn onAboutClosed(_: Id, _: Sel, note: Id) callconv(.c) void {
    const window = msg0(note, "object");
    if (window == about_panel) about_panel = null;
}

fn setImageSize(image: Id, width: f64, height: f64) void {
    const F = *const fn (Id, Sel, NSSize) callconv(.c) void;
    const f: F = @ptrCast(&objc_msgSend);
    f(image, selector("setSize:"), .{ .width = width, .height = height });
}

fn msgBool1(recv: Id, name: [*:0]const u8, arg: Id) u8 {
    const F = *const fn (Id, Sel, Id) callconv(.c) u8;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), arg);
}

fn fileTypes() ?Id {
    const list = msg0(class("NSMutableArray"), "array") orelse return null;
    const names = [_][*:0]const u8{ "z64", "n64", "v64" };
    for (names) |name| {
        const ext = msgStr(class("NSString"), "stringWithUTF8String:", name) orelse continue;
        _ = msg1(list, "addObject:", ext);
    }
    return list;
}

pub fn inform(title_text: [*:0]const u8, body_text: [*:0]const u8) void {
    const held = autorelease();
    defer drain(held);
    const alert = msg0(msg0(class("NSAlert"), "alloc"), "init") orelse return;
    const title = msgStr(class("NSString"), "stringWithUTF8String:", title_text) orelse return;
    const body = msgStr(class("NSString"), "stringWithUTF8String:", body_text) orelse return;
    const ok = msgStr(class("NSString"), "stringWithUTF8String:", "OK") orelse return;
    _ = msg1(alert, "setMessageText:", title);
    _ = msg1(alert, "setInformativeText:", body);
    _ = msg1(alert, "addButtonWithTitle:", ok);
    _ = msgI64(alert, "runModal");
}

pub fn open(bmp: []u8, width: u32, height: u32) error{Failed}!void {
    const held = autorelease();
    defer drain(held);
    const app = msg0(class("NSApplication"), "sharedApplication") orelse return error.Failed;
    _ = msg1u64(app, "setActivationPolicy:", 0);
    installAppIcon(app);
    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra-z64") orelse return error.Failed;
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
    drainEvents();
    pace();
    syncMenu();
    return msgBool(session.window, "isVisible") != 0;
}

pub fn pumpFor(seconds: f64) bool {
    if (session.window == null) return false;
    session.due = 0;
    // Let the window server enqueue the click, then deliver it. The close button hides the window.
    _ = CFRunLoopRunInMode(kCFRunLoopDefaultMode, seconds, 1);
    drainEvents();
    syncMenu();
    return msgBool(session.window, "isVisible") != 0;
}

fn nowUs() i64 {
    var ts: timespec = .{ .tv_sec = 0, .tv_nsec = 0 };
    _ = clock_gettime(clock_monotonic, &ts);
    return ts.tv_sec * 1_000_000 + @divTrunc(ts.tv_nsec, 1000);
}

/// Hold the frame until its time is up. A cartridge that runs slow is never held, and one that fell far behind starts a new schedule.
fn pace() void {
    const now = nowUs();
    if (session.due == 0 or now - session.due > 4 * period_us) session.due = now;
    session.due += period_us;
    while (session.window != null and msgBool(session.window, "isVisible") != 0) {
        const left = session.due - nowUs();
        if (left <= 0) return;
        const seconds = @as(f64, @floatFromInt(left)) / 1_000_000.0;
        _ = CFRunLoopRunInMode(kCFRunLoopDefaultMode, @min(seconds, 0.05), 1);
        drainEvents();
    }
}

const NSPoint = extern struct { x: f64, y: f64 };

fn syncMenu() void {
    const window = session.window orelse return;
    const escape = CGEventSourceKeyState(1, 53);
    if (escape and !session.escape_was) session.latched = !session.latched;
    session.escape_was = escape;
    var reveal = session.latched;
    if (!reveal) {
        const at = mousePoint(window);
        const bounds = viewBounds(msg0(window, "contentView") orelse return);
        const from_top = bounds.height - at.y;
        const zone: f64 = if (session.menu_on) 220 else 12;
        const hovering = at.x >= 0 and at.x <= bounds.width and from_top >= 0 and from_top <= zone;
        reveal = hovering or (session.menu_on and CGEventSourceButtonState(1, 0));
    }
    if (reveal == session.menu_on) return;
    session.menu_on = reveal;
    if (session.menu) |strip| _ = msg1u8(strip, "setHidden:", if (reveal) 0 else 1);
}

fn mousePoint(window: Id) NSPoint {
    const F = *const fn (Id, Sel) callconv(.c) NSPoint;
    const f: F = @ptrCast(&objc_msgSend);
    return f(window, selector("mouseLocationOutsideOfEventStream"));
}

fn viewBounds(view: Id) NSRect {
    const F = *const fn (Id, Sel) callconv(.c) NSRect;
    const f: F = @ptrCast(&objc_msgSend);
    return f(view, selector("bounds"));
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
    installAppIcon(app);

    const frame = NSRect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    const window = msgRectMask(msg0(class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame, 15, 2, 0) orelse return error.Failed;
    _ = msg1u8(window, "setReleasedWhenClosed:", 0);
    const title = msgStr(class("NSString"), "stringWithUTF8String:", "ultra-z64") orelse return error.Failed;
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

fn msg2(recv: Id, name: [*:0]const u8, a: Id, b: Id) Id {
    const F = *const fn (Id, Sel, Id, Id) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), a, b);
}

fn msgImage(recv: Id, name: [*:0]const u8, image: ?*anyopaque, size: NSSize) Id {
    const F = *const fn (Id, Sel, ?*anyopaque, NSSize) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), image, size);
}

fn msgAt(recv: Id, index: i64) Id {
    const F = *const fn (Id, Sel, i64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector("objectAtIndex:"), index);
}

fn msgSel(recv: Id, name: [*:0]const u8, action: Sel) void {
    const F = *const fn (Id, Sel, Sel) callconv(.c) void;
    const f: F = @ptrCast(&objc_msgSend);
    f(recv, selector(name), action);
}

fn controlState(recv: Id) i64 {
    const F = *const fn (Id, Sel) callconv(.c) i64;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector("state"));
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

fn msgF64(recv: Id, name: [*:0]const u8, value: f64) Id {
    const F = *const fn (Id, Sel, f64) callconv(.c) Id;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name), value);
}

fn msgI64(recv: Id, name: [*:0]const u8) i64 {
    const F = *const fn (Id, Sel) callconv(.c) i64;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name));
}

fn msgCstr(recv: Id, name: [*:0]const u8) ?[*:0]const u8 {
    const F = *const fn (Id, Sel) callconv(.c) ?[*:0]const u8;
    const f: F = @ptrCast(&objc_msgSend);
    return f(recv, selector(name));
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
