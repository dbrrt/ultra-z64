//! GTK 4 window for the frame on Linux. GTK is loaded when the first window opens, so the build needs no header, and a system without GTK or without a display reports no window.

const std = @import("std");
const dl = @import("dl.zig");
const speaker = @import("../audio/speaker.zig");
const logos = @import("logos");

const Obj = ?*anyopaque;

/// The calls this window makes. Each one has been in GTK 4 since 4.6 or earlier.
/// The file chooser and the picture's aspect call are the older ones on purpose. Their replacements need 4.10 and 4.8.
const Api = struct {
    g_main_context_iteration: *const fn (Obj, c_int) callconv(.c) c_int,
    g_main_context_pending: *const fn (Obj) callconv(.c) c_int,
    g_get_monotonic_time: *const fn () callconv(.c) i64,
    g_timeout_add: *const fn (c_uint, *const fn (?*anyopaque) callconv(.c) c_int, ?*anyopaque) callconv(.c) c_uint,
    g_source_remove: *const fn (c_uint) callconv(.c) c_int,
    g_usleep: *const fn (c_ulong) callconv(.c) void,
    g_set_prgname: *const fn ([*:0]const u8) callconv(.c) void,
    g_set_application_name: *const fn ([*:0]const u8) callconv(.c) void,
    g_malloc: *const fn (usize) callconv(.c) ?[*]u8,
    g_free: *const fn (?*anyopaque) callconv(.c) void,
    g_bytes_new_take: *const fn (?*anyopaque, usize) callconv(.c) Obj,
    g_bytes_new_static: *const fn ([*]const u8, usize) callconv(.c) Obj,
    g_bytes_unref: *const fn (Obj) callconv(.c) void,
    g_variant_new_string: *const fn ([*:0]const u8) callconv(.c) Obj,
    g_variant_get_string: *const fn (Obj, ?*usize) callconv(.c) [*:0]const u8,
    g_signal_connect_data: *const fn (Obj, [*:0]const u8, *const anyopaque, ?*anyopaque, ?*anyopaque, c_int) callconv(.c) c_ulong,
    g_object_unref: *const fn (Obj) callconv(.c) void,
    g_file_get_path: *const fn (Obj) callconv(.c) ?[*:0]u8,
    g_simple_action_group_new: *const fn () callconv(.c) Obj,
    g_simple_action_new: *const fn ([*:0]const u8, ?*const anyopaque) callconv(.c) Obj,
    g_simple_action_new_stateful: *const fn ([*:0]const u8, ?*const anyopaque, Obj) callconv(.c) Obj,
    g_simple_action_set_state: *const fn (Obj, Obj) callconv(.c) void,
    g_action_map_add_action: *const fn (Obj, Obj) callconv(.c) void,
    g_menu_new: *const fn () callconv(.c) Obj,
    g_menu_append: *const fn (Obj, [*:0]const u8, [*:0]const u8) callconv(.c) void,
    g_menu_append_submenu: *const fn (Obj, [*:0]const u8, Obj) callconv(.c) void,
    gdk_memory_texture_new: *const fn (c_int, c_int, c_int, Obj, usize) callconv(.c) Obj,
    gdk_texture_new_from_bytes: *const fn (Obj, ?*?*anyopaque) callconv(.c) Obj,
    gdk_display_get_default: *const fn () callconv(.c) Obj,
    gdk_display_get_clipboard: *const fn (Obj) callconv(.c) Obj,
    gdk_clipboard_set_text: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_init_check: *const fn () callconv(.c) c_int,
    gtk_window_new: *const fn () callconv(.c) Obj,
    gtk_window_set_title: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_window_set_resizable: *const fn (Obj, c_int) callconv(.c) void,
    gtk_window_set_child: *const fn (Obj, Obj) callconv(.c) void,
    gtk_window_set_modal: *const fn (Obj, c_int) callconv(.c) void,
    gtk_window_set_transient_for: *const fn (Obj, Obj) callconv(.c) void,
    gtk_window_present: *const fn (Obj) callconv(.c) void,
    gtk_window_close: *const fn (Obj) callconv(.c) void,
    gtk_window_is_active: *const fn (Obj) callconv(.c) c_int,
    gtk_widget_set_visible: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_get_mapped: *const fn (Obj) callconv(.c) c_int,
    gtk_widget_get_height: *const fn (Obj) callconv(.c) c_int,
    gtk_widget_set_halign: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_valign: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_margin_top: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_margin_bottom: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_margin_start: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_margin_end: *const fn (Obj, c_int) callconv(.c) void,
    gtk_widget_set_size_request: *const fn (Obj, c_int, c_int) callconv(.c) void,
    gtk_widget_add_css_class: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_widget_add_controller: *const fn (Obj, Obj) callconv(.c) void,
    gtk_widget_insert_action_group: *const fn (Obj, [*:0]const u8, Obj) callconv(.c) void,
    gtk_event_controller_key_new: *const fn () callconv(.c) Obj,
    gtk_event_controller_motion_new: *const fn () callconv(.c) Obj,
    gtk_event_controller_set_propagation_phase: *const fn (Obj, c_int) callconv(.c) void,
    gtk_overlay_new: *const fn () callconv(.c) Obj,
    gtk_overlay_set_child: *const fn (Obj, Obj) callconv(.c) void,
    gtk_overlay_add_overlay: *const fn (Obj, Obj) callconv(.c) void,
    gtk_picture_new: *const fn () callconv(.c) Obj,
    gtk_picture_set_paintable: *const fn (Obj, Obj) callconv(.c) void,
    gtk_picture_set_keep_aspect_ratio: *const fn (Obj, c_int) callconv(.c) void,
    gtk_picture_set_can_shrink: *const fn (Obj, c_int) callconv(.c) void,
    gtk_box_new: *const fn (c_int, c_int) callconv(.c) Obj,
    gtk_box_append: *const fn (Obj, Obj) callconv(.c) void,
    gtk_label_new: *const fn ([*:0]const u8) callconv(.c) Obj,
    gtk_label_set_wrap: *const fn (Obj, c_int) callconv(.c) void,
    gtk_label_set_max_width_chars: *const fn (Obj, c_int) callconv(.c) void,
    gtk_label_set_xalign: *const fn (Obj, f32) callconv(.c) void,
    gtk_button_new_with_label: *const fn ([*:0]const u8) callconv(.c) Obj,
    gtk_link_button_new_with_label: *const fn ([*:0]const u8, [*:0]const u8) callconv(.c) Obj,
    gtk_menu_button_new: *const fn () callconv(.c) Obj,
    gtk_menu_button_set_label: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_menu_button_set_has_frame: *const fn (Obj, c_int) callconv(.c) void,
    gtk_menu_button_set_menu_model: *const fn (Obj, Obj) callconv(.c) void,
    gtk_menu_button_get_popover: *const fn (Obj) callconv(.c) Obj,
    gtk_file_chooser_native_new: *const fn ([*:0]const u8, Obj, c_int, ?[*:0]const u8, ?[*:0]const u8) callconv(.c) Obj,
    gtk_file_chooser_add_filter: *const fn (Obj, Obj) callconv(.c) void,
    gtk_file_chooser_get_file: *const fn (Obj) callconv(.c) Obj,
    gtk_file_filter_new: *const fn () callconv(.c) Obj,
    gtk_file_filter_set_name: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_file_filter_add_pattern: *const fn (Obj, [*:0]const u8) callconv(.c) void,
    gtk_native_dialog_set_modal: *const fn (Obj, c_int) callconv(.c) void,
    gtk_native_dialog_show: *const fn (Obj) callconv(.c) void,
};

const horizontal: c_int = 0;
const vertical: c_int = 1;
const align_fill: c_int = 0;
const align_start: c_int = 1;
const align_end: c_int = 2;
const align_center: c_int = 3;
const phase_capture: c_int = 1;
const connect_swapped: c_int = 2;
const action_open: c_int = 0;
const response_accept: c_int = -3;
const rgba_premultiplied: c_int = 2;
const key_escape: c_uint = 0xff1b;
const string_type: *const anyopaque = "s";

const Session = struct {
    window: Obj = null,
    picture: Obj = null,
    strip: Obj = null,
    buttons: [3]Obj = @splat(null),
    open: bool = false,
    /// The picture has been laid out at the size it asked for and has let go of that size.
    sized: bool = false,
    /// A dialog is up. The window stays until the dialog closes.
    modal: bool = false,
    /// No cartridge runs. The menu stays in view so File can be found.
    idle: bool = false,
    menu_on: bool = false,
    latched: bool = false,
    inside: bool = false,
    pointer_y: f64 = 0,
    /// When the frame on screen has had its time, in microseconds.
    due: i64 = 0,
};

var gtk: Api = undefined;
var loaded: enum { untried, ready, missing } = .untried;
var session: Session = .{};
var keys: [256]bool = @splat(false);
var period_us: i64 = 1_000_000 / 60;
var rom_ready: bool = false;
var rom_path: [1024]u8 = undefined;
var rom_len: usize = 0;

fn ready() bool {
    if (loaded == .untried) {
        loaded = .missing;
        if (dl.load(Api, "libgtk-4.so.1")) |api| {
            gtk = api;
            // The desktop files the window and its recent cartridges under this name.
            gtk.g_set_prgname("ultra-z64");
            gtk.g_set_application_name("ultra-z64");
            if (gtk.gtk_init_check() != 0) loaded = .ready;
        }
    }
    return loaded == .ready;
}

pub fn alive() bool {
    return session.window != null;
}

/// Path chosen from File → Open ROM. The slice is valid until the next choice.
pub fn takeRom() ?[]const u8 {
    if (!rom_ready) return null;
    rom_ready = false;
    return rom_path[0..rom_len];
}

/// `code` is the hardware key code, which is the evdev code plus 8 on X11 and on Wayland.
pub fn keyDown(code: u16) bool {
    return code < keys.len and keys[code];
}

/// Frames a second the cartridge presents. `pump` holds each frame that long.
pub fn setRate(hz: u32) void {
    period_us = @divTrunc(1_000_000, @as(i64, @max(hz, 1)));
}

/// Copy one framebuffer into the picture. The texture stays at the framebuffer size, and the picture scales it.
pub fn paint(pixels: []const u8, width: u32, height: u32, win_w: u32, win_h: u32) error{Failed}!void {
    if (width == 0 or height == 0 or pixels.len < width * height * 4) return error.Failed;
    if (!ready()) return error.Failed;
    if (session.window == null) try openShell(win_w, win_h, true);
    try showFrame(pixels, width, height);
}

/// Show one frame and wait until the window closes.
pub fn show(pixels: []const u8, width: u32, height: u32, win_w: u32, win_h: u32) error{ Unsupported, Failed }!void {
    if (width == 0 or height == 0 or pixels.len < width * height * 4) return error.Failed;
    if (!ready()) return error.Unsupported;
    if (session.window == null) try openShell(win_w, win_h, false);
    try showFrame(pixels, width, height);
    while (session.open) {
        _ = gtk.g_main_context_iteration(null, 1);
        relax();
    }
}

fn showFrame(pixels: []const u8, width: u32, height: u32) error{Failed}!void {
    const len = @as(usize, width) * height * 4;
    const copy = gtk.g_malloc(len) orelse return error.Failed;
    @memcpy(copy[0..len], pixels[0..len]);
    // The framebuffer alpha is coverage. The window shows every pixel solid.
    var at: usize = 3;
    while (at < len) : (at += 4) copy[at] = 255;
    const bytes = gtk.g_bytes_new_take(copy, len) orelse return error.Failed;
    defer gtk.g_bytes_unref(bytes);
    const texture = gtk.gdk_memory_texture_new(@intCast(width), @intCast(height), rgba_premultiplied, bytes, @as(usize, width) * 4) orelse return error.Failed;
    defer gtk.g_object_unref(texture);
    gtk.gtk_picture_set_paintable(session.picture, texture);
}

fn openShell(win_w: u32, win_h: u32, menus: bool) error{Failed}!void {
    const window = gtk.gtk_window_new() orelse return error.Failed;
    gtk.gtk_window_set_title(window, "ultra-z64");
    const picture = gtk.gtk_picture_new();
    gtk.gtk_picture_set_keep_aspect_ratio(picture, 0);
    gtk.gtk_picture_set_can_shrink(picture, 1);
    // The picture asks for the size, not the window. A title bar GTK draws itself, as on Wayland, then adds to the window and takes nothing from the frame.
    gtk.gtk_widget_set_size_request(picture, @intCast(win_w), @intCast(win_h));
    const overlay = gtk.gtk_overlay_new();
    gtk.gtk_overlay_set_child(overlay, picture);
    gtk.gtk_window_set_child(window, overlay);
    session = .{ .window = window, .picture = picture, .open = true };
    connect(window, "close-request", &onCloseRequest, null);

    // The capture phase sees a key before a menu button can take it.
    const typed = gtk.gtk_event_controller_key_new();
    gtk.gtk_event_controller_set_propagation_phase(typed, phase_capture);
    connect(typed, "key-pressed", &onKeyPressed, null);
    connect(typed, "key-released", &onKeyReleased, null);
    gtk.gtk_widget_add_controller(window, typed);

    if (menus) addMenus(overlay);
    gtk.gtk_window_present(window);
}

fn connect(instance: Obj, signal: [*:0]const u8, handler: *const anyopaque, data: ?*anyopaque) void {
    _ = gtk.g_signal_connect_data(instance, signal, handler, data, null, 0);
}

const MenuItem = struct { title: [*:0]const u8, action: [*:0]const u8 };

const audio_items = [_]MenuItem{
    .{ .title = "Stereo", .action = "win.audio::stereo" },
    .{ .title = "Mono", .action = "win.audio::mono" },
    .{ .title = "Left", .action = "win.audio::left" },
    .{ .title = "Right", .action = "win.audio::right" },
    .{ .title = "Off", .action = "win.audio::off" },
};

/// The strip lies over the top of the picture and is hidden until the pointer or Escape asks for it.
fn addMenus(overlay: Obj) void {
    const group = gtk.g_simple_action_group_new();
    defer gtk.g_object_unref(group);
    addAction(group, "open", &onOpenRom);
    addAction(group, "close", &onClose);
    addAction(group, "controller", &onController);
    addAction(group, "about", &onAbout);
    const audio = gtk.g_simple_action_new_stateful("audio", string_type, gtk.g_variant_new_string(@tagName(speaker.mode())));
    connect(audio, "change-state", &onAudio, null);
    gtk.g_action_map_add_action(group, audio);
    gtk.g_object_unref(audio);
    gtk.gtk_widget_insert_action_group(session.window, "win", group);

    const strip = gtk.gtk_box_new(horizontal, 0);
    // The theme's own window colors, so the strip and its menus read the same in a light and a dark theme.
    gtk.gtk_widget_add_css_class(strip, "background");
    gtk.gtk_widget_set_halign(strip, align_fill);
    gtk.gtk_widget_set_valign(strip, align_start);

    const audio_menu = menuOf(&audio_items);
    defer gtk.g_object_unref(audio_menu);
    const settings = gtk.g_menu_new();
    defer gtk.g_object_unref(settings);
    gtk.g_menu_append_submenu(settings, "Audio", audio_menu);
    gtk.g_menu_append(settings, "Controller", "win.controller");
    const file = menuOf(&.{
        .{ .title = "Open ROM…", .action = "win.open" },
        .{ .title = "Close", .action = "win.close" },
    });
    defer gtk.g_object_unref(file);
    const help = menuOf(&.{.{ .title = "About", .action = "win.about" }});
    defer gtk.g_object_unref(help);

    session.buttons = .{
        pullDown(strip, "File", file),
        pullDown(strip, "Settings", settings),
        pullDown(strip, "Help", help),
    };
    gtk.gtk_widget_set_visible(strip, 0);
    gtk.gtk_overlay_add_overlay(overlay, strip);
    session.strip = strip;

    const pointer = gtk.gtk_event_controller_motion_new();
    connect(pointer, "enter", &onMotion, null);
    connect(pointer, "motion", &onMotion, null);
    connect(pointer, "leave", &onLeave, null);
    gtk.gtk_widget_add_controller(overlay, pointer);
}

fn addAction(group: Obj, name: [*:0]const u8, handler: *const anyopaque) void {
    const action = gtk.g_simple_action_new(name, null);
    connect(action, "activate", handler, null);
    gtk.g_action_map_add_action(group, action);
    gtk.g_object_unref(action);
}

fn menuOf(items: []const MenuItem) Obj {
    const menu = gtk.g_menu_new();
    for (items) |item| gtk.g_menu_append(menu, item.title, item.action);
    return menu;
}

fn pullDown(strip: Obj, name: [*:0]const u8, menu: Obj) Obj {
    const button = gtk.gtk_menu_button_new();
    gtk.gtk_menu_button_set_label(button, name);
    gtk.gtk_menu_button_set_has_frame(button, 0);
    gtk.gtk_menu_button_set_menu_model(button, menu);
    gtk.gtk_box_append(strip, button);
    return button;
}

fn menuOpen() bool {
    for (session.buttons) |button| {
        const popover = gtk.gtk_menu_button_get_popover(button orelse continue) orelse continue;
        if (gtk.gtk_widget_get_mapped(popover) != 0) return true;
    }
    return false;
}

fn onCloseRequest(_: Obj, _: ?*anyopaque) callconv(.c) c_int {
    if (!session.modal) close();
    return 1;
}

fn onClose(_: Obj, _: Obj, _: ?*anyopaque) callconv(.c) void {
    close();
}

/// The window hides and `pump` reports it gone. The command ends the run.
fn close() void {
    session.open = false;
    gtk.gtk_widget_set_visible(session.window, 0);
}

/// An open menu takes the keys. Every other key is the cartridge's, so Return on a menu button does not open it.
fn onKeyPressed(_: Obj, keyval: c_uint, keycode: c_uint, _: c_uint, _: ?*anyopaque) callconv(.c) c_int {
    if (menuOpen()) return 0;
    if (keycode >= keys.len) return 1;
    if (keyval == key_escape and !keys[keycode]) session.latched = !session.latched;
    keys[keycode] = true;
    return 1;
}

fn onKeyReleased(_: Obj, _: c_uint, keycode: c_uint, _: c_uint, _: ?*anyopaque) callconv(.c) void {
    if (keycode < keys.len) keys[keycode] = false;
}

fn onMotion(_: Obj, _: f64, y: f64, _: ?*anyopaque) callconv(.c) void {
    session.inside = true;
    session.pointer_y = y;
}

fn onLeave(_: Obj, _: ?*anyopaque) callconv(.c) void {
    session.inside = false;
}

fn onOpenRom(_: Obj, _: Obj, _: ?*anyopaque) callconv(.c) void {
    const chooser = gtk.gtk_file_chooser_native_new("Open ROM", session.window, action_open, null, null) orelse return;
    defer gtk.g_object_unref(chooser);
    const filter = gtk.gtk_file_filter_new();
    gtk.gtk_file_filter_set_name(filter, "Nintendo 64 cartridges");
    // The match is case-sensitive, and dumps are named both ways.
    const patterns = [_][*:0]const u8{ "*.z64", "*.n64", "*.v64", "*.Z64", "*.N64", "*.V64" };
    for (patterns) |pattern| gtk.gtk_file_filter_add_pattern(filter, pattern);
    gtk.gtk_file_chooser_add_filter(chooser, filter);
    gtk.g_object_unref(filter);

    var response: c_int = 0;
    connect(chooser, "response", &onResponse, &response);
    gtk.gtk_native_dialog_set_modal(chooser, 1);
    gtk.gtk_native_dialog_show(chooser);
    session.modal = true;
    while (response == 0) _ = gtk.g_main_context_iteration(null, 1);
    session.modal = false;
    if (response != response_accept) return;

    const picked = gtk.gtk_file_chooser_get_file(chooser) orelse return;
    defer gtk.g_object_unref(picked);
    const path = gtk.g_file_get_path(picked) orelse return;
    defer gtk.g_free(path);
    const bytes = std.mem.span(path);
    if (bytes.len == 0 or bytes.len > rom_path.len) return;
    @memcpy(rom_path[0..bytes.len], bytes);
    rom_len = bytes.len;
    rom_ready = true;
}

/// Every response GTK sends is negative, so zero means the chooser is still up.
fn onResponse(_: Obj, response: c_int, data: ?*anyopaque) callconv(.c) void {
    const slot: *c_int = @ptrCast(@alignCast(data));
    slot.* = response;
}

fn onAudio(action: Obj, value: Obj, _: ?*anyopaque) callconv(.c) void {
    const name = std.mem.span(gtk.g_variant_get_string(value, null));
    const picked = std.meta.stringToEnum(speaker.Mode, name) orelse return;
    speaker.setMode(picked);
    gtk.g_simple_action_set_state(action, value);
}

fn onController(_: Obj, _: Obj, _: ?*anyopaque) callconv(.c) void {
    inform("Controller", "Arrows are the pad. WASD is the stick. X is A, C is B, Z is Z, Return is Start, Q is L, and E is R. Escape shows the menu.");
}

fn onAbout(_: Obj, _: Obj, _: ?*anyopaque) callconv(.c) void {
    const dialog = gtk.gtk_window_new() orelse return;
    gtk.gtk_window_set_title(dialog, "");
    gtk.gtk_window_set_resizable(dialog, 0);
    const box = gtk.gtk_box_new(vertical, 0);
    gtk.gtk_widget_set_margin_top(box, 24);
    gtk.gtk_widget_set_margin_bottom(box, 24);
    gtk.gtk_widget_set_margin_start(box, 24);
    gtk.gtk_widget_set_margin_end(box, 24);
    gtk.gtk_widget_set_size_request(box, 252, -1);
    if (aboutIcon()) |icon| {
        const picture = gtk.gtk_picture_new();
        gtk.gtk_picture_set_paintable(picture, icon);
        gtk.gtk_picture_set_can_shrink(picture, 1);
        gtk.gtk_widget_set_size_request(picture, 112, 112);
        gtk.gtk_widget_set_halign(picture, align_center);
        gtk.gtk_widget_set_margin_bottom(picture, 16);
        gtk.gtk_box_append(box, picture);
        gtk.g_object_unref(icon);
    }
    const name = gtk.gtk_label_new("ultra-z64");
    gtk.gtk_widget_add_css_class(name, "title-1");
    gtk.gtk_label_set_xalign(name, 0.5);
    gtk.gtk_box_append(box, name);
    const version = gtk.gtk_label_new("Version 0.0.0");
    gtk.gtk_label_set_xalign(version, 0.5);
    gtk.gtk_widget_set_margin_top(version, 2);
    gtk.gtk_box_append(box, version);
    const tagline = gtk.gtk_label_new("A Nintendo 64 emulator in pure Zig.");
    gtk.gtk_label_set_wrap(tagline, 1);
    gtk.gtk_label_set_max_width_chars(tagline, 32);
    gtk.gtk_label_set_xalign(tagline, 0.5);
    gtk.gtk_widget_add_css_class(tagline, "dim-label");
    gtk.gtk_widget_set_margin_top(tagline, 4);
    gtk.gtk_box_append(box, tagline);
    const link = gtk.gtk_link_button_new_with_label("https://github.com/dbrrt/zig-ultra64", "What's new");
    gtk.gtk_widget_set_halign(link, align_center);
    gtk.gtk_widget_set_margin_top(link, 8);
    gtk.gtk_box_append(box, link);
    const copy = gtk.gtk_button_new_with_label("Copy Version Info");
    gtk.gtk_widget_set_margin_top(copy, 16);
    gtk.gtk_widget_set_size_request(copy, -1, 36);
    connect(copy, "clicked", &onAboutCopy, dialog);
    gtk.gtk_box_append(box, copy);
    gtk.gtk_window_set_child(dialog, box);
    const typed = gtk.gtk_event_controller_key_new();
    connect(typed, "key-pressed", &onDialogKey, dialog);
    gtk.gtk_widget_add_controller(dialog, typed);
    runModal(dialog);
}

fn aboutIcon() Obj {
    const bytes = gtk.g_bytes_new_static(logos.icon.ptr, logos.icon.len) orelse return null;
    defer gtk.g_bytes_unref(bytes);
    return gtk.gdk_texture_new_from_bytes(bytes, null);
}

fn onAboutCopy(_: Obj, dialog: ?*anyopaque) callconv(.c) void {
    _ = dialog;
    const display = gtk.gdk_display_get_default() orelse return;
    const clip = gtk.gdk_display_get_clipboard(display) orelse return;
    gtk.gdk_clipboard_set_text(clip, "ultra-z64 0.0.0");
}

pub fn inform(title: [*:0]const u8, body: [*:0]const u8) void {
    if (!ready()) return;
    const dialog = gtk.gtk_window_new() orelse return;
    gtk.gtk_window_set_title(dialog, title);
    gtk.gtk_window_set_resizable(dialog, 0);
    const box = gtk.gtk_box_new(vertical, 18);
    gtk.gtk_widget_set_margin_top(box, 18);
    gtk.gtk_widget_set_margin_bottom(box, 18);
    gtk.gtk_widget_set_margin_start(box, 18);
    gtk.gtk_widget_set_margin_end(box, 18);
    gtk.gtk_widget_set_size_request(box, 280, -1);
    const text = gtk.gtk_label_new(body);
    gtk.gtk_label_set_wrap(text, 1);
    gtk.gtk_label_set_max_width_chars(text, 44);
    gtk.gtk_label_set_xalign(text, 0);
    gtk.gtk_box_append(box, text);
    const ok = gtk.gtk_button_new_with_label("OK");
    gtk.gtk_widget_set_halign(ok, align_end);
    _ = gtk.g_signal_connect_data(ok, "clicked", @ptrCast(gtk.gtk_window_close), dialog, null, connect_swapped);
    gtk.gtk_box_append(box, ok);
    gtk.gtk_window_set_child(dialog, box);
    const typed = gtk.gtk_event_controller_key_new();
    connect(typed, "key-pressed", &onDialogKey, dialog);
    gtk.gtk_widget_add_controller(dialog, typed);
    runModal(dialog);
}

fn onDialogKey(_: Obj, keyval: c_uint, _: c_uint, _: c_uint, dialog: ?*anyopaque) callconv(.c) c_int {
    if (keyval != key_escape) return 0;
    gtk.gtk_window_close(dialog);
    return 1;
}

/// Show a dialog over the window and wait until it closes. The cartridge waits too.
fn runModal(dialog: Obj) void {
    var closed = false;
    connect(dialog, "close-request", &onDialogClosed, &closed);
    gtk.gtk_window_set_modal(dialog, 1);
    if (session.open) gtk.gtk_window_set_transient_for(dialog, session.window);
    gtk.gtk_window_present(dialog);
    const was = session.modal;
    session.modal = true;
    while (!closed) _ = gtk.g_main_context_iteration(null, 1);
    session.modal = was;
}

/// Zero lets GTK destroy the dialog.
fn onDialogClosed(_: Obj, data: ?*anyopaque) callconv(.c) c_int {
    const closed: *bool = @ptrCast(@alignCast(data));
    closed.* = true;
    return 0;
}

/// Handle what is waiting and hold the frame for its time. False means the window is gone.
pub fn pump() bool {
    if (!session.open) return false;
    session.idle = false;
    drain();
    pace();
    return settle();
}

/// Wait up to `seconds` for something to happen, with no cartridge running. False means the window is gone.
pub fn pumpFor(seconds: f64) bool {
    if (!session.open) return false;
    session.idle = true;
    session.due = 0;
    wait(@intFromFloat(seconds * 1000));
    return settle();
}

fn settle() bool {
    drain();
    if (!session.open) return false;
    relax();
    // A key let go while another window had the keyboard never reports its release.
    if (gtk.gtk_window_is_active(session.window) == 0) @memset(&keys, false);
    syncMenu();
    return true;
}

/// Once the window is up at its first size, the picture may shrink with it.
fn relax() void {
    if (session.sized or gtk.gtk_widget_get_height(session.picture) <= 0) return;
    session.sized = true;
    gtk.gtk_widget_set_size_request(session.picture, -1, -1);
}

fn drain() void {
    var left: u8 = 64;
    while (left > 0 and gtk.g_main_context_pending(null) != 0) : (left -= 1) {
        _ = gtk.g_main_context_iteration(null, 0);
    }
}

/// Sleep in the main loop, so a click or a redraw is handled as soon as it arrives.
fn wait(ms: c_uint) void {
    var fired = false;
    const id = gtk.g_timeout_add(ms, &onTimeout, &fired);
    _ = gtk.g_main_context_iteration(null, 1);
    if (!fired) _ = gtk.g_source_remove(id);
}

fn onTimeout(data: ?*anyopaque) callconv(.c) c_int {
    const fired: *bool = @ptrCast(@alignCast(data));
    fired.* = true;
    return 0;
}

/// Hold the frame until its time is up. A cartridge that runs slow is never held, and one that fell far behind starts a new schedule.
fn pace() void {
    const now = gtk.g_get_monotonic_time();
    if (session.due == 0 or now - session.due > 4 * period_us) session.due = now;
    session.due += period_us;
    while (session.open) {
        const left = session.due - gtk.g_get_monotonic_time();
        if (left <= 0) return;
        if (left < 1000) return gtk.g_usleep(@intCast(left));
        wait(@intCast(@divTrunc(left, 1000)));
    }
}

fn syncMenu() void {
    const strip = session.strip orelse return;
    var reveal = session.latched or session.idle or menuOpen();
    if (!reveal and session.inside) {
        const zone: f64 = if (session.menu_on) @floatFromInt(gtk.gtk_widget_get_height(strip) + 8) else 12;
        reveal = session.pointer_y <= zone;
    }
    if (reveal == session.menu_on) return;
    session.menu_on = reveal;
    gtk.gtk_widget_set_visible(strip, @intFromBool(reveal));
}
