# Contract: Clamp

Two texels at `0x800`: `0xF800`, then `0x07C0`. The tile size has a
high s of 1.0, which is the field 4. Clamp is set on s. The rectangle
covers x 0 through 2.

The presented pixels are red, green, green. The next pixel stays clear.

A tile with mirror set writes nothing. The first pixel stays whatever
it was, and the run stops.

The wave 028 rectangle, on a tile with clamp clear, is still red,
green, blue, white, then clear.

| Word | Value |
|------|-------|
| Tile, clamp on s | `0x3510020000000200` |
| Tile size, high s 1.0 | `0x3200000000004000` |
| Rectangle through x 2 | `0x2400800000000000` |
