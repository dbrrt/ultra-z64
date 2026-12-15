# Data model: Integer CPU

## Integer file

| Field | Rule |
|-------|------|
| r0–r31 | 64-bit. r0 reads as 0. A write to r0 is discarded. |
| hi, lo | 64-bit. Written by multiply, divide, and the move-to instructions. |
| pc | Virtual address of the next instruction to retire, or of the instruction that stopped the run. |
| link | Empty, or one physical address from `LL` or `LLD`. |
| delay | Empty, or one instruction already fetched that retires before the branch target. |

## Run

| Field | Rule |
|-------|------|
| count | Remaining instructions. Delay slots consume it. Zero means stop, success. |
| stopped | Set when an encoding this wave does not retire is reached. |

A successful run ends with `count` zero and `stopped` clear. A stopped
run reports the program counter of the offending instruction.

## Instruction

Fetched as a big-endian word at `pc`. The contract names which encodings
retire and which stop.
