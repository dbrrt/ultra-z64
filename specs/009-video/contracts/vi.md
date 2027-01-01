# Contract: Video and the MIPS interface

## Video registers, base `0x04400000`

| Offset | Name |
|--------|------|
| `0x00` | Control. Bits 1:0 are the pixel size: 0 blank, 2 sixteen-bit, 3 thirty-two-bit. Bit 4 is the divot filter. Bits 9:8 at 0 or 1 turn the edge filter on. |
| `0x04` | Origin, physical, bits 23:0. |
| `0x08` | Width in pixels. |
| `0x0C` | Interrupt line. |
| `0x10` | Current line. A write clears the video interrupt bit and leaves the line unchanged. |
| `0x18` | Vertical sync. Stored. Wave 010 wraps the line here. |
| `0x24` | Horizontal range. Start bits 25:16, end bits 9:0. On a full field, an end at or before the start presents black. |
| `0x28` | Vertical range. Start bits 25:16, end bits 9:0. |
| `0x30` | Horizontal scale. |
| `0x34` | Vertical scale. |

Identity scale is low 12 bits `0x400` and offset bits 27:16 clear, on
both scale registers. Any other value makes present return an error.

Height is `(end - start) / 2` when `end` is greater than `start`.
Otherwise present errors. A frame that would read past RDRAM errors.

## Pixels

16-bit, big-endian: bits 15:11 red, 10:6 green, 5:1 blue, 0 alpha.
Each 5-bit field `abcde` expands to `abcdeabc`. Alpha expands to 0 or
255.

The display processor also keeps the coverage of each 16-bit pixel, in
eighths. With the edge filter on, a pixel covered by less than 8 mixes
with the whole pixels around it. With the divot filter on, a pixel next
to such an edge then takes the middle value of itself and its left and
right neighbors. A frame with no partial coverage is unchanged.

32-bit, big-endian byte order: red, green, blue, alpha, copied through.

## MI registers, base `0x04300000`

| Offset | Name |
|--------|------|
| `0x00` | Mode. Stored. |
| `0x04` | Version. Reads `0x02020102`. Writes ignored. |
| `0x08` | Interrupt pending. Bit 0 SP, 1 SI, 2 AI, 3 VI, 4 PI, 5 DP. |
| `0x0C` | Mask write. |

Mask write pairs, low bit clears, high bit sets, in order: SP, SI, AI,
VI, PI, DP. A read of the mask returns the current mask in the same
bit positions as the pending register.

## Interrupt

When the current line equals the interrupt line, pending bit 3 sets.
The bit stays set when the line moves on. A write to the current-line
register clears it. If mask bit 3 is set, Cause bit 10 sets. The CPU
takes ExcCode 0 when Status bit 10, Status bit 0, and both exception
levels allow it, at the next instruction boundary.

PI finish from wave 008 sets pending bit 4 by the same rule. SI finish
sets pending bit 1. SP, AI, and DP stay clear until their waves.

## Fixture

Origin physical `0x00001000`. Width 8. Vertical range start 0, end 16,
so height 8. Both scales `0x400`. Control pixel size 2.

The 64 source pixels are the 16-bit value `0xF800` (red, alpha clear)
for the first row and `0x07C0` (green) for the other seven. The first
presented pixel is red 255, green 0, blue 0, alpha 0. A green pixel is
red 0, green 255, blue 0, alpha 0. `0xF800` is red `11111`, which
expands to `11111111`. `0x07C0` is green `11111`.

The interrupt fixture writes interrupt line 2 and current line 2 with
the VI mask set and Status interrupts enabled, and expects one handler
entry.
