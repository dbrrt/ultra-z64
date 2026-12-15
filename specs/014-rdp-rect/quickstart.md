# Quickstart: RDP rectangles

## Prerequisites

Waves 009 and 013 pass. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The fill test presents the 8 by 8 red rectangle from
[contracts/rect.md](./contracts/rect.md), then the striped and 32-bit
colors. The copy test presents four texels and a flipped 2 by 2. A
color image outside main memory stops the run and writes nothing. The
wave 013 trace still matches, along with the wave 003 pin, the wave
010 rectangle, and the wave 012 vector sum.

## Done when

`zig build test` passes, and the presented 8 by 8 fill is 64 red pixels.
