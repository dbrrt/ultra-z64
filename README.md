<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.png">
    <img src="assets/logo.png" alt="ultra64" width="480">
  </picture>
</h1>

<p align="center">
<b>A Nintendo 64 emulator in pure Zig.</b>
</p>

<p align="center">
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
  <a href="https://github.com/dbrrt/ultra-z64/actions/workflows/ci.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/dbrrt/ultra-z64/ci.yml?branch=main&label=tests" /></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#usage">Usage</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

```bash
zig build run -- demo --frames 1 --out frame.ppm
```

## Install

ultra64 builds on Zig 0.16 and 0.17.

```bash
zig fetch --save git+https://github.com/dbrrt/zig-ultra64.git
```

```zig
const ultra64_dep = b.dependency("ultra64", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("ultra64", ultra64_dep.module("ultra64"));
```

A checkout can use `.ultra64 = .{ .path = "../zig-ultra64" }` instead of a fetch.

## Features

- The `ultra64` module borrows the cartridge bytes you pass in.
- The `ultra64` command boots that image, writes a PPM, or opens a window.
- On macOS the window shows the frame. The close button ends the run.
- Other systems report that they cannot open a window.
- `zig build wasm` builds the browser player.

## Quick start

Open the window, then choose a cartridge from File.

```bash
just dev
```

## Usage

`header` prints the cartridge header. `demo` shows the built-in rectangle. `run` boots a file.

A window with no frame count runs until you close it. A file-only run stops after 2000000 instructions. On macOS the picture fills the window. Move the pointer to the top edge, or press Escape, to show File, Settings, and Help. On macOS the window plays the cartridge audio. Settings → Audio chooses stereo, mono, the left channel, the right channel, or off.

| Name | What it does |
| --- | --- |
| `--window` | Open the frame on macOS |
| `--frames N` | Stop after N blanks |
| `--instructions N` | Stop after N retired instructions |
| `--out PATH` | Write the last frame as a PPM |
| `--cic ID` | Cartridge identity, a number or `homebrew` |
| `--memory N` | Memory size in MiB |
| `--video ntsc\|pal\|mpal` | Video standard |

Arrows are the pad, WASD is the stick, X is A, C is B, Z is Z, Return is Start, Q is L, and E is R. Escape shows the menu.

## Build from source

Clone the repo, then run a task.

| Task | Description |
| --- | --- |
| `zig build test` | Run the tests |
| `zig build run -- …` | Run the ultra64 command |
| `zig build wasm` | Build the browser player |
| `just rebuild` | Delete the Zig cache and open Super Mario 64 |
