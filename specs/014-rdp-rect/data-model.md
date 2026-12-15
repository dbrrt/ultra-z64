# Data model: RDP rectangles

The command port and the trace are unchanged from wave 013.

## ColorImage

| Field | Constraint |
|-------|------------|
| set | Starts false. A set-color-image command sets it. While false, a rectangle writes no pixel and the run continues. |
| format | Starts at 0. A painted image must be 0 (RGBA). Any other format refuses the rectangle. |
| size | Starts at 0. Fill allows 2 (16-bit) and 3 (32-bit). Copy allows 2 only. Any other size refuses the rectangle. |
| width | The 10-bit field plus one, so the range is 1 to 4096. This is the row stride in pixels. It does not clip. |
| address | The low 24 bits. A covered pixel that would leave main memory refuses the rectangle before any of its pixels are written. |

## FillColor

| Field | Constraint |
|-------|------------|
| value | Starts at 0. On a 16-bit image, even x uses bits 31:16 and odd x uses bits 15:0. On a 32-bit image, the word is written big-endian. |

## Scissor

| Field | Constraint |
|-------|------------|
| ulx, uly, lrx, lry | Each is a raw 12-bit 10.2 coordinate. All start at 0, which includes no row. |

A pixel is kept when its x is inside the inclusive horizontal edges and its y is from the upper edge up to but not including the lower edge. The interlace bits are stored nowhere and change nothing.

## Cycle

| Field | Constraint |
|-------|------------|
| kind | Bits 53:52 of the other-modes word. 0 is one-cycle, 1 is two-cycle, 2 is copy, 3 is fill. Starts at 0. |

One-cycle and two-cycle rectangles write no pixel and do not stop the run. Fill mode paints the fill color for a fill rectangle and for a texture rectangle. Copy mode paints a texture rectangle and refuses a fill rectangle.

## Modes

| Field | Constraint |
|-------|------------|
| perspective | Bit 51. Starts clear. A set bit refuses a copy. |
| tlut | Bit 47. Starts clear. A set bit refuses a copy. |
| alpha_compare | Bit 0. Starts clear. A set bit refuses a copy. |

The other mode bits are kept on the stored word and do not change a pixel in this wave.

## Tile

Eight tiles. Every field starts at zero. A copy or a load uses a tile only when `format` is 0, `size` is 2, and the clamp, mirror, mask, shift, and palette fields are zero.

| Field | Constraint |
|-------|------------|
| format | Bits 55:53. |
| size | Bits 52:51. |
| line | Bits 49:41. TMEM words per row. |
| address | Bits 40:32. A TMEM word index. Byte 0 of that word is texel (0, 0). |
| palette | Bits 23:20. Must be 0 for a copy or a load. |
| clamp_s, clamp_t | Bits 9 and 19. Must be clear. |
| mirror_s, mirror_t | Bits 8 and 18. Must be clear. |
| mask_s, mask_t | Bits 7:4 and 17:14. Must be 0. |
| shift_s, shift_t | Bits 3:0 and 13:10. Must be 0. |

## TextureImage

| Field | Constraint |
|-------|------------|
| set | Starts false. A load before it is set is refused. |
| format | Must be 0 for a load. |
| size | Must be 2 for a load. |
| width | The 10-bit field plus one. |
| address | The low 24 bits of the texture image in main memory. |

## TextureMemory

| Field | Constraint |
|-------|------------|
| bytes | 4096 bytes. Starts at zero. A load that would write past the end writes none of that load and stops the run. |

Load Block copies `(lower_right.s - upper_left.s) + 1` texels when `dxt` is 0 and the count is at most 2048. Load Tile copies the inclusive rectangle whose 10.2 coordinates have a zero fraction. A later copy in the same list reads those texels.
