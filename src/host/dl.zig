//! Load a system library when the command first needs it. The build needs no header and no development package.

const std = @import("std");

/// Every field of `Api` is a C function pointer named after its symbol. Null means the library or one of the symbols is missing.
pub fn load(comptime Api: type, name: [*:0]const u8) ?Api {
    const lib = std.c.dlopen(name, .{ .NOW = true }) orelse return null;
    var api: Api = undefined;
    inline for (comptime symbols(Api)) |symbol| {
        const found = std.c.dlsym(lib, symbol) orelse return null;
        @field(api, symbol) = @ptrCast(@alignCast(found));
    }
    return api;
}

/// Zig 0.17 lists a struct's field names on their own. 0.16 lists whole fields.
fn symbols(comptime Api: type) []const [:0]const u8 {
    const info = @typeInfo(Api).@"struct";
    if (@hasField(@TypeOf(info), "field_names")) {
        return info.field_names;
    } else {
        var names: [info.fields.len][:0]const u8 = undefined;
        for (info.fields, &names) |field, *slot| slot.* = field.name;
        const done = names;
        return &done;
    }
}
