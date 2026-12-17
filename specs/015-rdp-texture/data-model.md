# Data model: Textured triangles

ColorImage, Scissor, Cycle, Modes, Tile, TextureImage, and
TextureMemory are unchanged from wave 014. This wave adds Triangle.

## Triangle

One command. It is painted only when Cycle.kind is 0, the texture bit
is set, the shade bit is clear, and the depth bit is clear. Any other
triangle writes no pixel and does not stop the run.

| Field | Constraint |
|-------|------------|
| lft | Bit 55 of the first word. When set, the major edge is the left edge. |
| tile | Bits 50:48 of the first word. The Tile must be plain RGBA16 or the triangle is refused. |
| yh, ym, yl | Signed 14-bit 11.2 values. A nonzero fraction refuses the triangle. Rows run from yh, included, to yl, excluded. The minor edge is xm above ym and xl at and below ym. |
| xh, xm, xl | Signed 15.16 values in the high half of the next three words, in the order xl, xh, xm. A nonzero low 16 bits refuses the triangle. |
| dxhdy, dxmdy, dxldy | Signed 15.16 slopes in the low half of those same words. A nonzero low 16 bits refuses the triangle. Each slope is added once per row. |
| s, dsdx, dsdy, t, dtdx, dtdy | Signed 16.16 values in the low half of the six words that follow the edges. The texel is the whole part. A negative whole part refuses the triangle. |
| span_limit | At most 64 pixels inside the scissor. One more refuses the triangle before any of its pixels are written. |

The two words after the six coefficients are stored and are not read
by the walk.

## Cycle

| Field | Constraint |
|-------|------------|
| kind | Unchanged. Only kind 0 paints a triangle. Kinds 1, 2, and 3 leave it unpainted and do not stop the run. |

## Modes

| Field | Constraint |
|-------|------------|
| perspective | Unchanged. A set bit refuses a textured triangle. |
| tlut | Unchanged. A set bit refuses a textured triangle. |
| alpha_compare | Unchanged. A set bit refuses a textured triangle. |

## ColorImage

| Field | Constraint |
|-------|------------|
| set | Unchanged. While false, a triangle writes no pixel and the run continues. |
| format | A painted triangle requires 0. Any other format refuses it. |
| size | A painted triangle requires 2. Any other size refuses it. |
