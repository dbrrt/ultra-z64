# Data model: RSP scalar

## DataMemory

| Field | Constraint |
|-------|------------|
| bytes | Exactly 4096 bytes. Physical `0x04000000` through `0x04000FFF`. Starts zero. |

Scalar loads and stores use only this memory. The address is the low
12 bits. A multi-byte access wraps inside these 4096 bytes. The main
processor's access must lie entirely inside the range and must be
naturally aligned.

## InstructionMemory

| Field | Constraint |
|-------|------------|
| bytes | Exactly 4096 bytes. Physical `0x04001000` through `0x04001FFF`. Starts zero. |

Fetches are 32-bit and word-aligned. The main processor's access must
lie entirely inside the range.

## ScalarFile

| Field | Constraint |
|-------|------------|
| r | 32 registers of 32 bits. Start at zero. |
| r0 | Register 0 reads as zero and ignores writes. |

## ProgramCounter

| Field | Constraint |
|-------|------------|
| pc | 12-bit byte address. The low two bits are zero. Starts at zero. Wraps from `0xFFC` to `0x000`. A write while halted stores `value & 0xFFC` and discards a pending delay slot. |

## Status

| Field | Constraint |
|-------|------------|
| halted | Starts true. Read bit 0. |
| broke | Starts false. Read bit 1. Break sets it. Only the clear-broke write clears it. |
| dma_busy | Always reads 0. Read bit 2. |
| dma_full | Always reads 0. Read bit 3. |
| io_busy | Always reads 0. Read bit 4. |
| sstep | Starts false. Read bit 5. After one retired opcode with this set, halted becomes true. |
| intbreak | Starts false. Read bit 6. |
| signals | Eight bits, SIG0 at read bit 7 through SIG7 at read bit 14. Start at zero. No effect besides the bits. |

A write that sets and clears the same flag leaves that flag unchanged.
Write bit 0 clears halted, bit 1 sets it, bit 2 clears broke, bit 3
clears the RSP interrupt, bit 4 sets it, bit 5 clears single-step, bit
6 sets it, bit 7 clears interrupt-on-break, bit 8 sets it. Signal 0's
clear is write bit 9 and its set is write bit 10, then the same pair
for each next signal.

## Semaphore

| Field | Constraint |
|-------|------------|
| bit | Zero or one. Starts at zero. A read returns it and then sets it. A write stores bit 0 of the written word. |

## Transfer

| Field | Constraint |
|-------|------------|
| sp_addr | Bits 11:3 and bit 12 (0 data, 1 instruction). Low three bits stay zero. A write is pending until a length write. A read returns the current transfer. |
| ram_addr | Low 24 bits, low three bits zero. Same pending rule. |
| row_bytes | `(length & 0xFF8) + 8`. At least 8, a multiple of 8, at most 4096. |
| rows | `((length >> 12) & 0xFF) + 1`. From 1 to 256. |
| skip | `(length >> 20) & 0xFF8`. Added in main memory between rows, not after the last row, and never in RSP memory. |

Writing read-length copies main memory into the selected bank. Writing
write-length copies the other way. Both length registers then read back
the same word: the skip in bits 31:20, count 0, and `0xFF8` in the low
field. The bank wraps inside its own 4096 bytes. An address outside
RDRAM fails before any byte is written. Busy and full stay clear.

## Run

| Field | Constraint |
|-------|------------|
| budget | A positive count of scalar instructions, including delay slots. A halted processor retires zero. |
| stopped | A missing opcode, a vector opcode, a branch in a delay slot, or a failed transfer sets this and retires nothing further. |

Break sets halted and broke and does not set stopped. The main
processor keeps retiring.
