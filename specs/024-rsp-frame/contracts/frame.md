# Contract: RSP frame

The RSP program stores this list in its data memory, selects that
memory, starts the list at 0, ends it at 40, and breaks.

| Order | Word |
|-------|------|
| Fill mode | `0x2F30000000000000` |
| Scissor | `0x2D0000000001C020` |
| 16-bit image at `0x1000` | `0x3F10000700001000` |
| Fill color | `0x37000000F800F800` |
| Fill rectangle | `0x3601C01C00000000` |

The main processor copies the program, writes status 1, and programs
an 8 by 8 16-bit frame whose origin is `0x1000`.

After one blank the run has retired 1127 instructions. All 64 pixels
are `(255, 0, 0, 0)`. A second run retires 1127 and presents the same
pixels. The list has no triangle. The wave 003 pin still matches.
