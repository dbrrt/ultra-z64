# Data model: Primitive color

## Primitive

| Field | Constraint |
|-------|------------|
| set | Command `0x3A` stores the color. Until then a one-cycle rectangle writes nothing. |
| red | Bits 31:24. The stored pixel uses the top 5 bits. |
| green | Bits 23:16. The stored pixel uses the top 5 bits. |
| blue | Bits 15:8. The stored pixel uses the top 5 bits. Alpha is not stored. The 16-bit alpha bit is 0. |

## Rectangle

| Field | Constraint |
|-------|------------|
| cycle | Mode bits 53:52 equal to 0. Two-cycle mode writes nothing. |
| shape | Command `0x36`, coverage unchanged from the fill pin. The 8 by 8 word is `0x3601C01C00000000`. The one-pixel word is `0x3600000000000000`. |
| image | A 16-bit color image, as the fill pin uses. Any other size is refused and writes nothing. |
