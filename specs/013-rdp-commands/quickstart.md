# Quickstart: RDP commands

## Prerequisites

Waves 011 and 012 pass. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The command test writes the fixture in
[contracts/rdp.md](./contracts/rdp.md) and expects three trace entries,
a set display interrupt, and an unchanged sentinel byte. It runs a
second time. A short triangle and an out-of-range list add nothing and
stop the run. A list in data memory, a frozen end write, and a mode
clear of the display interrupt are checked. The wave 003 pin, the wave
010 rectangle, and the wave 012 vector sum still match.

## Done when

`zig build test` passes, and the fixture trace is the fill color, the
rectangle, and the full sync.
