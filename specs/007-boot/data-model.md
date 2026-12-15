# Data model: Boot

## Request

| Field | Rule |
|-------|------|
| image | Restored cartridge, length at least `0x1000`. |
| identity | One of the seven names. |
| video | NTSC, PAL, or MPAL. Default NTSC. |
| memory | 4 or 8 MiB. |

A failed check returns before RDRAM is written.

## Boot info

Seven big-endian words at physical `0x300`. The contract names each
word.

## Machine after boot

| Field | Rule |
|-------|------|
| pc | Adjusted entry. |
| gpr | Zero, except the stack pointer and the five boot registers. |
| status | `0x34000000`. |
| config | `0x7006E463`. |
| count, compare | Zero. |
| rdram | The copy, and the boot-info words. All other bytes still zero. |
