# Contract: Fill and copy rectangles

The command port, the trace, and the wave 013 fixture are unchanged.
Painting happens after a command is traced, before the end write
returns. A refused command writes none of its own pixels.

## Coverage

Coordinates below are the raw 12-bit fields. The upper-left pixel is
the field divided by 4. The lower-right pixel is that quotient, plus
one when the low two bits are nonzero. Both pixels are included.

The scissor uses the same pixels. X is included through the lower
right. Y is included up to but not including the lower right.

## Words

| Command | Word |
|---------|------|
| Fill mode | `0x2F30000000000000` |
| Copy mode | `0x2F20000000000000` |
| Scissor, x 0 through 7 and y below 8 | `0x2D0000000001C020` |
| 16-bit RGBA image, width 8, at `0x1000` | `0x3F10000700001000` |
| 32-bit RGBA image, width 8, at `0x1000` | `0x3F18000700001000` |
| Fill color `0xF800F800` | `0x37000000F800F800` |
| Fill color `0xF80007C0` | `0x37000000F80007C0` |
| Fill color `0xFF0000FF` | `0x37000000FF0000FF` |
| Fill rectangle, pixels 0 through 7 | `0x3601C01C00000000` |
| RGBA16 tile, line 1, TMEM 0 | `0x3510020000000000` |
| Copy step, one texel per pixel | `0x0000000010000400` |

A texture rectangle in fill mode uses the same corners as the fill
rectangle and ignores its second word.

## Fill fixture

The list is fill mode, the scissor, the 16-bit image, the red fill
color, and the fill rectangle. The presented frame is 8 by 8. All 64
pixels are red 255, green 0, blue 0, alpha 0. The byte at `0x1080` is
unchanged. A second run matches.

The striped color presents even x from `0xF800` and odd x from
`0x07C0`. The 32-bit color presents red 255, green 0, blue 0, alpha 255.

A rectangle whose lower-right x is 7.25 includes pixel 8. A scissor
that starts at x 4 leaves x 0 through 3 unchanged. A rectangle on row 1
leaves row 0 unchanged.

## Copy fixture

Four texels at `0x800`: `0xF800`, `0x07C0`, `0x003E`, `0xFFFF`.

The list is copy mode, a scissor through x 7 and y below 1, the 16-bit
image, a texture image of width 4 at `0x800`, the tile, Load Block with
word `0x3300000000003000`, and this texture rectangle:

| Word | Value |
|------|-------|
| 0 | `0x2400C00000000000` |
| 1 | `0x0000000010000400` |

The presented row is red, green, blue, then white. Pixel `(4, 0)` is
unchanged.

A 2 by 2 image uses Load Tile word `0x3400000000004004` and texture
image width 2. The unflipped rectangle is `0x2400400400000000` plus the
copy step. The flipped rectangle is `0x2500400400000000` plus the same
step. Flipped pixels are red, blue, green, white.

## Refusals

These write no pixel of the refused command and stop the run:

- A fill rectangle in copy mode.
- A copy onto a 32-bit image, or any image whose size is not 16-bit or whose format is not RGBA.
- A derivative other than the copy step, a negative texel, or a fractional start texel.
- Clamp, mirror, shift, a nonzero mask, a nonzero palette, perspective, a palette lookup, or alpha compare.
- A color image or a texture read that would leave main memory.
- A load with nonzero `dxt`, a count above 2048, or a write past texture memory.

A triangle, and a rectangle in one-cycle or two-cycle mode, write no
pixel and do not stop the run. The wave 013 fixture still matches.

## Pins that still hold

The wave 003 register pin, the wave 010 rectangle, the wave 012 vector
sum, and the wave 013 trace. Physical `0x04900000` still errors.
