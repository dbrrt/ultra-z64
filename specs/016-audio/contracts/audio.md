# Contract: Audio samples

## Registers, base `0x04500000`

Word access. Any other offset in this range is an error.

| Offset | Name | Write | Read |
|--------|------|-------|------|
| `0x00` | DRAM address | Bits 23:3 stored. Bits 2:0 forced 0. | Remaining length. |
| `0x04` | Length | Bits 17:3 stored. Bits 2:0 forced 0. Starts the copy when enable is set and the stored length is not 0. | Remaining length. |
| `0x08` | Control | Bit 0 is enable. | Remaining length. |
| `0x0C` | Status | Any write clears the audio interrupt. | The bits below. |
| `0x10` | Sample period | Bits 13:0 stored and reported to the caller. | Remaining length. |
| `0x14` | Bit period | Bits 3:0 stored and reported to the caller. | Remaining length. |

Status bits when a length write returns:

| Bit | Value |
|-----|-------|
| 31, 0 | Full. 0. |
| 30 | Busy. 0. |
| 25 | Enable. |
| 24, 20 | 1. |
| 19, 16, 14:1 | 0. |

The audio interrupt is MIPS-interface pending bit 2. It sets when a
length is consumed. A status write clears it. Mask bit 2 raises Cause
bit 10 while the pending bit is set.

## Copy

The length is the byte count, not one less. The copy finishes before
the length write returns. Bytes are copied in order from RDRAM into the
next free bytes of the caller buffer. One stereo sample is four bytes,
left halfword then right halfword.

A disabled interface, or a length of zero after the low bits are
cleared, copies nothing and does not interrupt. A copy past RDRAM, or
past the free bytes of the caller buffer, copies nothing and stops the
run. The check is made before any byte of that copy is written.

The stored sample period and bit period do not delay the copy. The copy
does not read the wall clock and does not by itself advance the timer.

## Fixture

Thirty-two stereo samples are the 128 bytes `0x00` through `0x7F` at
RDRAM address 0. Enable is 1. The caller buffer is 128 bytes. Writing
length 128 returns those bytes, remaining length 0, and pending bit 2.
Status bit 30 is clear. A second run matches.

Writing sample period 1103 and bit period 15 reports those values. A
read of offset `0x10` returns the remaining length.

A length write with enable clear changes no sample byte. A length whose
RDRAM range passes the end of memory changes no sample byte and stops
the run.
