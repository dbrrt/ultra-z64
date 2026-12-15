# Quickstart: Video

## Prerequisites

Waves 002 and 004 pass. Zig 0.16.0.

## Validate

```sh
zig build test
```

The present test stores the 8 by 8 pattern and compares 64 pixels to
[contracts/vi.md](./contracts/vi.md). The interrupt test expects one
handler entry, then none when the mask is clear. A bad scale returns
no pixels. Physical `0x04900000` still errors.

## Done when

`zig build test` passes, including the earlier pins.
