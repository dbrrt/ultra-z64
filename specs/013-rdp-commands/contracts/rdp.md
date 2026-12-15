# Contract: RDP commands

## Command port

The eight words at `0x04100000` repeat every `0x20` bytes through
`0x041FFFFC`. A word access uses `(address - 0x04100000) & 0x1F`.
Any other width is an error and writes nothing.

| Offset | Name | Access |
|--------|------|--------|
| `0x00` | Start | Stored, low three bits forced zero. Sets start-pending. Does not read commands. |
| `0x04` | End | Stored, low three bits forced zero. Reads the list unless frozen or flushed. |
| `0x08` | Current | Read only. |
| `0x0C` | Status | Read and write layouts below. |
| `0x10` | Clock | Reads zero. Writes ignored. |
| `0x14` | Command busy | Reads zero. Writes ignored. |
| `0x18` | Pipe busy count | Reads zero. Writes ignored. |
| `0x1C` | Texture-memory busy | Reads zero. Writes ignored. |

Status read: bit 0 source select, 1 freeze, 2 flush, 5 pipe, 10 start
pending. The other bits read zero.

Status write, low bit clears and high bit sets: source select, freeze,
flush. Writing both leaves the flag as it was. Bit 9 clears the clock
counter, which stays zero. Clearing freeze reads a range that was
stored while frozen. Setting flush discards the range.

The scalar processor reaches these eight words as control registers
`c8` through `c15`.

## Span test

| Address | Name |
|---------|------|
| `0x04200000` | Test bist |
| `0x04200004` | Test mode |
| `0x04200008` | Buffer address |
| `0x0420000C` | Buffer data |

Word access only. The written word is stored and read back. No test runs.
Any other address in this area is an error.

## Commands

The opcode is bits 61:56 of the first word. Bits 63:62 are ignored.
Words are 64-bit and big-endian.

| Opcode | Name | Words |
|--------|------|-------|
| `0x00`–`0x07`, `0x10`–`0x23`, `0x31` | No operation | 1 |
| `0x08`–`0x0F` | Triangle | 4, plus 8 when bit 2 is set, plus 8 when bit 1 is set, plus 2 when bit 0 is set |
| `0x24`, `0x25` | Texture rectangle, texture rectangle flip | 2 |
| `0x26` | Sync load | 1 |
| `0x27` | Sync pipe | 1 |
| `0x28` | Sync tile | 1 |
| `0x29` | Sync full | 1. Sets display interrupt bit 5. Clears the pipe flag. |
| `0x2A` | Set key green/blue | 1 |
| `0x2B` | Set key red | 1 |
| `0x2C` | Set convert | 1 |
| `0x2D` | Set scissor | 1 |
| `0x2E` | Set primitive depth | 1 |
| `0x2F` | Set other modes | 1 |
| `0x30` | Load TLUT | 1 |
| `0x32` | Set tile size | 1 |
| `0x33` | Load block | 1 |
| `0x34` | Load tile | 1 |
| `0x35` | Set tile | 1 |
| `0x36` | Fill rectangle | 1 |
| `0x37` | Set fill color | 1 |
| `0x38` | Set fog color | 1 |
| `0x39` | Set blend color | 1 |
| `0x3A` | Set primitive color | 1 |
| `0x3B` | Set environment color | 1 |
| `0x3C` | Set combine | 1 |
| `0x3D` | Set texture image | 1 |
| `0x3E` | Set depth image | 1 |
| `0x3F` | Set color image | 1 |

Fill rectangle and texture rectangle corners, each 12 bits in 10.2
format: lower-right x in bits 55:44, lower-right y in bits 43:32,
upper-left x in bits 23:12, upper-left y in bits 11:0. The fill color
is bits 31:0 of the set-fill-color word.

A triangle, a fill rectangle, and a texture rectangle change no pixel.

Mode register `0x04300000` bit 11 clears display interrupt bit 5. The
written mode word is still what a later read returns.

## Source

Source select clear: the address is a main-memory address. The list
must lie inside main memory.

Source select set: an address below `0x1000`, or from `0x04000000`
through `0x04000FFF`, is data memory. Any other address is an error.

## Fixture

Three words at main memory address 0. End address 24.

| Word | Meaning |
|------|---------|
| `0x37000000F800F800` | Set fill color `0xF800F800` |
| `0x3602002000000000` | Fill rectangle, upper left `(0, 0)`, lower right `(0x20, 0x20)` |
| `0x2900000000000000` | Sync full |

The trace has those three opcodes, in order. The current address is
24. Display interrupt bit 5 is set. The pipe flag is clear. The byte
at main memory `0x100` is unchanged. A second run matches.

A one-word buffer whose opcode is `0x08` adds nothing and stops the
run. An end address of `0x400008` with start `0x400000` on a 4 MiB
machine does the same.

## Pins that still hold

The wave 003 register pin, the wave 010 rectangle, and the wave 012
vector sum. Physical `0x04900000` still errors.
