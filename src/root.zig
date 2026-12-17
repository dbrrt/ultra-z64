//! ultra64 borrows cartridge bytes. This module does not open a path.

const std = @import("std");

pub const cart = @import("cart.zig");
pub const bus = @import("bus.zig");
pub const machine = @import("machine.zig");
pub const cpu = @import("cpu.zig");
pub const cop0 = @import("cop0.zig");
pub const cop1 = @import("cop1.zig");
pub const boot = @import("boot.zig");
pub const ai = @import("ai.zig");
pub const save = @import("save.zig");
pub const pi = @import("pi.zig");
pub const si = @import("si.zig");
pub const vi = @import("vi.zig");
pub const mi = @import("mi.zig");
pub const run = @import("run.zig");
pub const tlb = @import("tlb.zig");
pub const rsp = @import("rsp.zig");
pub const rdp = @import("rdp.zig");

pub const Machine = machine.Machine;
pub const Width = bus.Width;
pub const Space = bus.Space;
pub const Fault = bus.Fault;

pub const Order = cart.Order;
pub const Header = cart.Header;
pub const Image = cart.Image;
pub const RestoreError = cart.RestoreError;
pub const default_limit = cart.default_limit;
pub const restore = cart.restore;
pub const formatReport = cart.formatReport;

test {
    std.testing.refAllDecls(@This());
    _ = cart;
    _ = bus;
    _ = machine;
    _ = cpu;
    _ = cop0;
    _ = cop1;
    _ = boot;
    _ = ai;
    _ = save;
    _ = pi;
    _ = si;
    _ = vi;
    _ = mi;
    _ = run;
    _ = tlb;
    _ = rsp;
    _ = rdp;
}
