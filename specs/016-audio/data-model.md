# Data model: Audio samples

## Transfer

One interface. A length write with enable set consumes the length.
A disabled write, or a length that aligns to zero, stores the length
and consumes nothing.

| Field | Constraint |
|-------|------------|
| address | Bits 23:3 of the address write. Bits 2:0 are 0. The bytes are read from RDRAM at this address. |
| length | Bits 17:3 of the length write. Bits 2:0 are 0. This is the remaining byte count. A consumed length becomes 0. A value of 0 copies nothing. |
| enable | Bit 0 of the control write. When clear, a length write copies nothing and does not interrupt. |
| period | Bits 13:0 of the sample-period write. Reported to the caller. A register read returns `length`, not this field. |
| bit_period | Bits 3:0 of the bit-period write. Reported to the caller. A register read returns `length`, not this field. |
| interrupt | Set when a length is consumed. Cleared by any status write. Samples are unchanged. |

## SampleBuffer

Borrowed from the caller. It starts empty for a run.

| Field | Constraint |
|-------|------------|
| bytes | The caller's slice. The copy appends at `used`. |
| used | The number of bytes already returned. A copy that would pass the end of `bytes` writes nothing and stops the run. |

## Status

Read-only. A write clears `Transfer.interrupt` and changes no other field.

| Field | Constraint |
|-------|------------|
| full | Bit 31 and bit 0. Both 0 when a length write returns. This wave does not queue a second buffer. |
| busy | Bit 30. 0 when a length write returns. |
| enabled | Bit 25. Mirrors `Transfer.enable`. |
| constants | Bit 24 and bit 20 read as 1. |
| clocks | Bit 19, bit 16, and bits 14:1 read as 0. They do not tick. |

## Interrupt line

The audio interrupt is MIPS-interface pending bit 2. When that bit is
masked on, Cause bit 10 follows it. Clearing the audio interrupt clears
the line when no other masked bit is pending.
