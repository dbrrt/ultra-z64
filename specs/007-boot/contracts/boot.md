# Contract: Boot

## Identities

| Identity | Program counter | Seed |
|----------|-----------------|------|
| homebrew | header entry | `0x3F` |
| 6101 | header entry | `0x3F` |
| 6102 | header entry | `0x3F` |
| 6103 | header entry − `0x100000` | `0x78` |
| 6105 | header entry | `0x91` |
| 6106 | header entry − `0x200000` | `0x85` |
| 7102 | `0x80000480` | `0x3F` |

The header entry is the big-endian word at offset `0x08`. Subtraction is
32-bit. The program counter is that 32-bit value, zero-extended.

## Copy

Source offset `0x1000`. Destination is the physical address of the
program counter, which for a kseg0 entry is the low 29 bits. Length is
the minimum of 1 MiB, the bytes after offset `0x1000`, and the bytes
from the destination to the end of RDRAM. The bytes at `0x40`–`0xFFF`
are not copied and are not executed.

## Boot info at physical `0x300`

| Offset | Word | Value |
|--------|------|-------|
| `0x00` | video | 0 PAL, 1 NTSC, 2 MPAL |
| `0x04` | rom type | 0 cartridge |
| `0x08` | rom base | `0xB0000000` |
| `0x0C` | reset | 0 cold |
| `0x10` | chip | 6101, 6102, 6103, 6105, 6106, 7102, or 0 for homebrew |
| `0x14` | version | 0 |
| `0x18` | memory | `0x400000` or `0x800000` |

## Registers

| Register | Value |
|----------|-------|
| r29, stack | `0xFFFFFFFFA4001FF0` |
| r19 | 0, rom type |
| r20 | video standard, the same number as the boot-info word |
| r21 | 0, cold reset |
| r22 | seed from the table |
| r23 | 0 |
| every other r0–r31 | 0 |
| Status | `0x34000000` |
| Config | `0x7006E463` |
| PRId | `0x00000B22` |
| Count, Compare, Cause | 0 |

Status `0x34000000` enables coprocessor 0 and coprocessor 1 and sets the
64-bit floating-point register file. Interrupts are disabled.

## Fixture

The test builds an image of `0x1008` bytes. The header is the wave 001
fixture, with entry `0x80000400`. The eight bytes at offset `0x1000`
are `01 02 03 04 05 06 07 08`. After a homebrew boot of a 4 MiB NTSC
machine:

- the program counter is `0x80000400`
- the word at physical `0x400` is `0x01020304`
- physical `0x300` holds video 1, rom type 0, base `0xB0000000`, reset 0, chip 0, version 0, memory `0x400000`
- r29, r19, r20, r21, r22 match the table with seed `0x3F` and video 1

A second call with identity 6103 and header entry `0x80125C00` yields
program counter `0x80025C00` and does not require those bytes to exist
past the header for the program-counter check. The copy length may be
zero when the image is exactly `0x1000` bytes. An image of `0x1000`
bytes is legal for that check. The homebrew fixture is the `0x1008`
byte image.
