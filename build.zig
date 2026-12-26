const std = @import("std");

fn linkWindow(mod: *std.Build.Module, target: std.Build.ResolvedTarget) void {
    switch (target.result.os.tag) {
        .macos => {
            mod.link_libc = true;
            mod.linkFramework("AppKit", .{});
            mod.linkFramework("CoreFoundation", .{});
            mod.linkFramework("CoreGraphics", .{});
            mod.linkFramework("AudioToolbox", .{});
        },
        // The command loads GTK 4 and ALSA at run time. libc is the loader, and nothing else is linked.
        .linux => mod.link_libc = true,
        else => {},
    }
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    // A Debug interpreter is several times slower than the cartridge. Play builds default to ReleaseFast.
    // Zig 0.16 names the mode OptimizeMode with .Debug/.ReleaseFast; 0.17 uses Optimize with .debug/.fast.
    const debug_play = if (comptime @hasField(@TypeOf(optimize), "debug")) optimize == .debug else optimize == .Debug;
    const fast_play = if (comptime @hasField(@TypeOf(optimize), "fast")) .fast else .ReleaseFast;
    const play_optimize = if (debug_play and !b.user_input_options.contains("optimize")) fast_play else optimize;

    const mod = b.addModule("ultra_z64", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const logos = b.createModule(.{
        .root_source_file = b.path("assets/logos.zig"),
        .target = target,
        .optimize = optimize,
    });

    const play_lib = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = play_optimize,
    });
    const play_logos = b.createModule(.{
        .root_source_file = b.path("assets/logos.zig"),
        .target = target,
        .optimize = play_optimize,
    });
    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/cli.zig"),
        .target = target,
        .optimize = play_optimize,
    });
    exe_mod.addImport("ultra_z64", play_lib);
    linkWindow(exe_mod, target);
    exe_mod.addImport("logos", play_logos);
    const exe = b.addExecutable(.{ .name = "ultra-z64", .root_module = exe_mod });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    // Zig 0.17 forwards `zig build run -- …` with addPassthruArgs. 0.16 still exposes b.args.
    if (comptime @hasDecl(std.Build.Step.Run, "addPassthruArgs")) {
        run_cmd.addPassthruArgs();
    } else if (b.args) |args| {
        run_cmd.addArgs(args);
    }
    const run_step = b.step("run", "Run ultra-z64");
    run_step.dependOn(&run_cmd.step);

    const lib_tests = b.addTest(.{ .root_module = mod });
    const run_lib_tests = b.addRunArtifact(lib_tests);

    const options = b.addOptions();
    options.addOptionPath("ultra_z64_exe", exe.getEmittedBin());
    const cli_mod = b.createModule(.{
        .root_source_file = b.path("src/cli.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "ultra_z64", .module = mod },
            .{ .name = "build_options", .module = options.createModule() },
        },
    });
    linkWindow(cli_mod, target);
    cli_mod.addImport("logos", logos);
    const cli_tests = b.addTest(.{ .root_module = cli_mod });
    const run_cli_tests = b.addRunArtifact(cli_tests);

    const player_mod = b.createModule(.{
        .root_source_file = b.path("src/wasm.zig"),
        .target = target,
        .optimize = optimize,
    });
    const player_tests = b.addTest(.{ .root_module = player_mod });
    const run_player_tests = b.addRunArtifact(player_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_lib_tests.step);
    test_step.dependOn(&run_cli_tests.step);
    test_step.dependOn(&run_player_tests.step);

    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
        // The vector unit and the pixel mixer work on whole vectors. Every current browser runs these.
        .cpu_features_add = std.Target.wasm.featureSet(&.{.simd128}),
    });
    const wasm_mod = b.createModule(.{
        .root_source_file = b.path("src/wasm.zig"),
        .target = wasm_target,
        .optimize = fast_play,
        .strip = true,
    });
    const wasm = b.addExecutable(.{
        .name = "ultra-z64",
        .root_module = wasm_mod,
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;
    const install_wasm = b.addInstallArtifact(wasm, .{});
    const wasm_step = b.step("wasm", "Build the browser player");
    wasm_step.dependOn(&install_wasm.step);
}
