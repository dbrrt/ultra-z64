# Data model: RSP frame

## Program

| Field | Constraint |
|-------|------------|
| words | 28 scalar words. They store the five commands, set source select, write start 0 and end 40, and break. |
| copy | The main processor writes those words to instruction memory before it clears halt. |
| start | Status value 1. Halt clears. Interrupt-on-break stays clear. |

## List

| Field | Constraint |
|-------|------------|
| source | RSP data memory. Source select is set before the end write. |
| commands | `0x2F30000000000000`, `0x2D0000000001C020`, `0x3F10000700001000`, `0x37000000F800F800`, `0x3601C01C00000000`. No triangle. |
| image | 16-bit color at main-memory `0x1000`, width 8. |

## Frame

| Field | Constraint |
|-------|------------|
| video | 16-bit, origin `0x1000`, width 8, vertical range 16, vertical sync 32. |
| blank | The first blank. |
| retired | 1127. |
| pixels | 64 pixels, each `(255, 0, 0, 0)`. |
