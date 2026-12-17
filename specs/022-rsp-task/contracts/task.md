# Contract: RSP task

The main processor writes these words, then writes status `0x101`,
then reads status until bit 1 is set.

| Memory | Word |
|--------|------|
| Data offset 0 | 2 |
| Data offset 4 | 3 |
| Instruction word 0 | `0x8C010000` |
| Instruction word 1 | `0x8C020004` |
| Instruction word 2 | `0x00221821` |
| Instruction word 3 | `0xAC030008` |
| Instruction word 4 | `0x0000000D` |

After the wait:

| Result | Value |
|--------|-------|
| Data offset 8 | 5 |
| RSP interrupt | MIPS-interface pending bit 0 set |
| Main processor | Not stopped |
| Display-processor trace | Empty |

A second run of the same program stores 5. The vector-wave sum still
matches.
