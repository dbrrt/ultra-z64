# Contract: Textured triangles

The command port, the trace, and the wave 014 fill and copy fixtures
are unchanged. Painting happens after a command is traced, before the
end write returns. A refused triangle writes none of its own pixels.

## Words

| Command | Word |
|---------|------|
| One-cycle mode | `0x2F00000000000000` |
| Scissor, x 0 through 7 and y below 8 | `0x2D0000000001C020` |
| 16-bit RGBA image, width 8, at `0x1000` | `0x3F10000700001000` |
| Texture image, width 2, at `0x800` | `0x3D10000100000800` |
| RGBA16 tile, TMEM 0 | `0x3510020000000000` |
| Load Tile, 2 by 2 | `0x3400000000004004` |

The triangle is opcode `0x0A`: textured, no shade, no depth. Twelve
words.

| Word | Value | Meaning |
|------|-------|---------|
| 0 | `0x0A80000000080008` | Left edge is the major edge. Top 0, middle 2, bottom 2, in pixels. |
| 1 | `0x0002000000000000` | Lower edge x is 2. Slope 0. |
| 2 | `0x0000000000000000` | Major edge x is 0. Slope 0. |
| 3 | `0x0002000000000000` | Middle edge x is 2. Slope 0. |
| 4 | `0x0000000000000000` | S is 0. |
| 5 | `0x0000000000010000` | dS/dx is 1. |
| 6 | `0x0000000000000000` | dS/dy is 0. |
| 7 | `0x0000000000000000` | T is 0. |
| 8 | `0x0000000000000000` | dT/dx is 0. |
| 9 | `0x0000000000010000` | dT/dy is 1. |
| 10 | `0x0000000000000000` | Ignored. |
| 11 | `0x0000000000000000` | Ignored. |

Y values in that first word are 11.2, so 8 means pixel 2. Rows are
pixels 0 and 1. On both rows the left edge is 0 and the right edge is
2, so x is 0 and 1.

## Triangle fixture

Four texels at `0x800`, width 2: `0xF800`, `0x07C0` on the first row
and `0x003E`, `0xFFFF` on the second.

The list is one-cycle mode, the scissor, the color image, the texture
image, the tile, Load Tile, and the twelve triangle words.

The presented frame is 8 wide and 2 high. Pixel `(0, 0)` is red,
`(1, 0)` is green, `(2, 0)` is unchanged. Pixel `(0, 1)` is blue,
`(1, 1)` is white, `(2, 1)` is unchanged. The byte at `0x1080` is
unchanged. A second run matches. Count is unchanged.

## Still unpainted

These write no pixel and do not stop the run:

- Opcode `0x08`, and any triangle with shade or depth.
- A triangle in two-cycle, copy, or fill mode.
- A one-cycle or two-cycle rectangle.
- No color image, or a scissor that includes no row.

## Refusals

These write no pixel of the refused command and stop the run:

- A nonzero fraction on yh, ym, yl, or on an edge x or slope.
- Perspective, a palette lookup, or alpha compare.
- A tile that is not plain RGBA16, or a color image that is not 16-bit RGBA.
- A negative texel, a texel past texture memory, or a pixel past main memory.
- More than 64 pixels inside the scissor. The 65-pixel check uses a color image of width 65 at `0x1000`, scissor `0x2D00000000100004`, and edges at x 0 and x 65 for one row.
