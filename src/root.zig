//! ultra-z64 borrows cartridge bytes. This module does not open a path.

const std = @import("std");

pub const cart = @import("cart/cart.zig");
pub const bus = @import("bus/bus.zig");
pub const machine = @import("machine/machine.zig");
pub const cpu = @import("cpu/cpu.zig");
pub const cop0 = @import("cpu/cop0.zig");
pub const cop1 = @import("cpu/cop1.zig");
pub const boot = @import("cart/boot.zig");
pub const ai = @import("audio/ai.zig");
pub const save = @import("cart/save.zig");
pub const pi = @import("bus/pi.zig");
pub const si = @import("bus/si.zig");
pub const mempak = @import("bus/mempak.zig");
pub const vi = @import("video/vi.zig");
pub const coverage = @import("video/coverage.zig");
pub const mi = @import("bus/mi.zig");
pub const run = @import("machine/run.zig");
pub const tlb = @import("cpu/tlb.zig");
pub const rsp = @import("rsp/rsp.zig");
pub const rdp = @import("rdp/rdp.zig");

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
    _ = mempak;
    _ = vi;
    _ = coverage;
    _ = mi;
    _ = run;
    _ = tlb;
    _ = rsp;
    _ = rdp;
}
