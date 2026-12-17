# Quickstart: Textured triangles

## Prerequisites

Wave 014 passes. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The triangle test presents the 2 by 2 block from
[contracts/triangle.md](./contracts/triangle.md). A fractional edge and
a 65-pixel triangle stop the run and write nothing. The wave 014 fill
and copy still match, along with the wave 003 pin, the wave 010
rectangle, and the wave 012 vector sum.

## Done when

`zig build test` passes, and the four covered pixels are red, green,
blue, and white.
