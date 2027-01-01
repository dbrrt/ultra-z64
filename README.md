<h1 align="center">
  <img src="assets/icon.png" alt="ultra-z64" width="240">
</h1>

<p align="center">
<b>A Nintendo 64 emulator in pure Zig.</b><br>
Runs in a window on macOS and Linux, in the browser, or as a Zig library.
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: GPL-2.0" src="https://img.shields.io/badge/License-GPL--2.0-blue.svg" /></a>
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16 and 0.17" src="https://img.shields.io/badge/zig-0.16%20%7C%200.17-f7a41d.svg" /></a>
  <a href="https://github.com/dbrrt/ultra-z64/actions/workflows/test.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/dbrrt/ultra-z64/test.yml?branch=main&label=tests" /></a>
</p>

<p align="center">
  <a href="https://dbrrt.github.io/ultra-z64/">Play in the browser</a> ·
  <a href="https://dbrrt.github.io/ultra-z64/docs/">Docs</a>
</p>

| | | |
| :---: | :---: | :---: |
| <img src="assets/sm64.png" alt="Super Mario 64" width="260"> | <img src="assets/mk64.png" alt="Mario Kart 64" width="260"> | <img src="assets/oot.png" alt="Ocarina of Time" width="260"> |
| <img src="assets/mm.png" alt="Majora's Mask" width="260"> | <img src="assets/pm.png" alt="Paper Mario" width="260"> | <img src="assets/eb64.png" alt="Excitebike 64" width="260"> |

## Quick start

You need [Zig 0.16 or 0.17](https://ziglang.org/download/). On Linux, the window also uses GTK 4 and ALSA, loaded at run time.

```bash
git clone https://github.com/dbrrt/ultra-z64
cd ultra-z64
zig build -Doptimize=ReleaseFast run -- window
```

Choose **File**, then **Open ROM**, or start a cartridge directly with `run -- run game.z64 --window`.

See the docs for the [keys](https://dbrrt.github.io/ultra-z64/docs/controls) and the [command options](https://dbrrt.github.io/ultra-z64/docs/command).

## Use as a library

```bash
zig fetch --save git+https://github.com/dbrrt/ultra-z64.git
```

```zig
const ultra_z64 = b.dependency("ultra_z64", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("ultra_z64", ultra_z64.module("ultra_z64"));
```

## Development

`zig build test` runs the tests and `zig build wasm` builds the browser player. The [development page](https://dbrrt.github.io/ultra-z64/docs/development) has the rest.

## License

[GPL-2.0](LICENSE), and so are contributions.
