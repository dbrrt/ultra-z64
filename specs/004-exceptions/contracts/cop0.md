# Contract: Coprocessor 0

## Registers

| Number | Name | This wave |
|--------|------|-----------|
| 0 | Index | Stored. TLB use is wave 005. |
| 1 | Random | Stored. TLB use is wave 005. |
| 2 | EntryLo0 | Stored. |
| 3 | EntryLo1 | Stored. |
| 4 | Context | Stored. |
| 5 | PageMask | Stored. |
| 6 | Wired | Stored. |
| 8 | BadVAddr | Written by an address error. |
| 9 | Count | Advances by one per retired instruction. |
| 10 | EntryHi | Stored. |
| 11 | Compare | A write clears the timer bit. |
| 12 | Status | Reset value `0x00400004`. |
| 13 | Cause | Exception code, branch-delay bit, timer bit. |
| 14 | EPC | Restart address. |
| 15 | PRId | Reads `0x00000B22`. Writes ignored. |
| 16 | Config | Reset value `0x7006E463`. |
| 17 | LLAddr | Physical address of the last link load. |
| 18 | WatchLo | Stored. No watch exception. |
| 19 | WatchHi | Stored. No watch exception. |
| 20 | XContext | Stored. |
| 26 | Parity / CacheErr | Stored. No cache exception. |
| 28 | TagLo | Stored. |
| 29 | TagHi | Stored. |
| 30 | ErrorEPC | Used by the return when the error level is set. |

Other numbers stop the coprocessor move as a reserved instruction.

## Status bits that this wave honors

| Bit | Meaning |
|-----|---------|
| 0 | Master interrupt enable. |
| 1 | Exception level. |
| 2 | Error level. |
| 15:8 | Interrupt mask. Bit 15 is the timer. |
| 22 | Boot vector. |
| 26 | 64-bit floating-point registers. Stored. Wave 006 reads it. |
| 28 | Coprocessor 1 enable. |

Kernel mode ignores the coprocessor 0 enable. User mode is wave 005.
Until then the machine is kernel.

## Vectors

| Cause | Vector | Boot vector |
|-------|--------|-------------|
| General | `0x80000180` | `0xBFC00380` |

TLB vectors arrive in wave 005.

## ExcCode

| Code | Name | When |
|------|------|------|
| 0 | Int | Timer, and later the RCP line. |
| 4 | AdEL | Unaligned load, or a load the bus rejected for alignment. |
| 5 | AdES | Unaligned store. |
| 8 | Sys | SYSCALL. |
| 9 | Bp | BREAK. |
| 10 | RI | Reserved encoding. |
| 11 | CpU | Coprocessor 1 disabled, or any coprocessor 2 instruction. |
| 12 | Ov | Signed overflow of ADD, ADDI, SUB, DADD, DADDI, DSUB. |
| 13 | Tr | A trap instruction whose condition is true. |

Codes 1, 2, 3, 6, 7, 15, and 23 are not raised in this wave.

## Return

The return instruction clears the exception level and jumps to EPC when
the error level is clear. When the error level is set, it clears that
level and jumps to ErrorEPC. The branch-delay bit is cleared.

## Timer

After Count's low 32 bits equal Compare, Cause bit 15 is set. A write to
Compare clears it. The interrupt is taken at the next instruction
boundary when Status bit 0 and Status bit 15 are set and both exception
levels are clear.

## What still stops

A branch or jump in a delay slot stops the run. An unknown physical
address stops the run with the bus error. Neither becomes an exception
in this wave.
