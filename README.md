<h1 align="center">
  <img src="assets/icon.png" alt="ultra-z64" width="240">
</h1>

<p align="center">
<b>A Nintendo 64 emulator in pure Zig.</b>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: GPL-2.0" src="https://img.shields.io/badge/License-GPL--2.0-blue.svg" /></a>
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
  <a href="https://github.com/dbrrt/zig-ultra64/actions/workflows/test.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/dbrrt/zig-ultra64/test.yml?branch=main&label=tests" /></a>
</p>

<p align="center">
  <a href="https://dbrrt.github.io/ultra-z64/">Website</a> ·
  <a href="https://dbrrt.github.io/ultra-z64/docs/">Docs</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#usage">Usage</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#license">License</a>
</p>

<details>
<summary>Screenshots</summary>

<table>
<tr>
<td width="50%" align="center" valign="top">
<img src="assets/sm64.png" alt="Super Mario 64" width="400">
<br>
<b>Super Mario 64</b>
</td>
<td width="50%" align="center" valign="top">
<img src="assets/mk64.png" alt="Mario Kart 64" width="400">
<br>
<b>Mario Kart 64</b>
</td>
</tr>
<tr>
<td width="50%" align="center" valign="top">
<img src="assets/oot.png" alt="Ocarina of Time" width="400">
<br>
<b>Ocarina of Time</b>
</td>
<td width="50%" align="center" valign="top">
<img src="assets/mm.png" alt="Majora's Mask" width="400">
<br>
<b>Majora's Mask</b>
</td>
</tr>
<tr>
<td width="50%" align="center" valign="top">
<img src="assets/pm.png" alt="Paper Mario" width="400">
<br>
<b>Paper Mario</b>
</td>
<td width="50%" align="center" valign="top">
<img src="assets/eb64.png" alt="Excitebike 64" width="400">
<br>
<b>Excitebike 64</b>
</td>
</tr>
</table>

</details>

```bash
zig build run -- demo --frames 1 --out frame.ppm
```

## Install

ultra-z64 builds on Zig 0.16 and 0.17.

```bash
zig fetch --save git+https://github.com/dbrrt/zig-ultra64.git
```

```zig
const ultra_z64_dep = b.dependency("ultra_z64", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("ultra_z64", ultra_z64_dep.module("ultra_z64"));
```

A checkout can use `.ultra_z64 = .{ .path = "../zig-ultra64" }` instead of a fetch.

## Features

- The `ultra_z64` module borrows the cartridge bytes you pass in.
- The `ultra-z64` command boots that image, writes a PPM, or opens a window on macOS and Linux.
- `zig build wasm` builds the browser player.

## Quick start

Open the window, then choose a cartridge from File.

```bash
just dev
```

## Usage

`header` prints the cartridge header. `demo` shows the built-in rectangle. `run` boots a file. On macOS and Linux, `--window` shows the frame and plays audio; Escape opens the menu.

| Name | What it does |
| --- | --- |
| `--window` | Open the frame in a window |
| `--frames N` | Stop after N blanks |
| `--instructions N` | Stop after N retired instructions |
| `--out PATH` | Write the last frame as a PPM |
| `--cic ID` | Cartridge identity, a number or `homebrew` |
| `--memory N` | Memory size in MiB |
| `--video ntsc\|pal\|mpal` | Video standard |

Arrows are the pad, WASD is the stick, X is A, C is B, Z is Z, Return is Start, Q is L, and E is R.

On Linux the window is GTK 4 and the audio is ALSA. The command loads both when a window opens, so the build needs no development packages. Without GTK 4 or a display, the command reports `cannot open a window`.

## Build from source

Clone the repo, then run a task.

| Task | Description |
| --- | --- |
| `zig build test` | Run the tests |
| `zig build run -- …` | Run the ultra-z64 command |
| `zig build wasm` | Build the browser player |
| `just site` | Build the website and docs into `web/dist`. Needs Node.js and [omint](https://github.com/dbrrt/openmint) |
| `just rebuild` | Delete the Zig cache and open Super Mario 64 |

## License

[GPL-2.0](LICENSE). Contributions submitted for inclusion in ultra-z64 are licensed as GPL-2.0, with no additional terms.
