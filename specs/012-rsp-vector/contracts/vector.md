# Contract: RSP vector

Lane 0 is the most significant lane. In data memory it occupies the
first two bytes of the vector. Selector 0 and 1 keep lane order.
Selector 2 repeats lanes 0, 2, 4, 6. Selector 3 repeats 1, 3, 5, 7.
Selectors 4 through 7 repeat a group of four. Selectors 8 through 15
broadcast lane `selector - 8`.

An aligned quad load or store moves sixteen bytes. A quad access that
begins inside a sixteen-byte line moves only the bytes from that
address through the end of the line. Every other vector load or store
uses the byte count and the address multiple named by its operation,
and wraps inside data memory.

The accumulator lane is 48 bits. A fractional multiply stores
`(signed_product << 1) + 0x8000` and writes the saturated middle
slice. Saturation uses `0x8000` for a negative overflow and `0x7FFF`
for a positive overflow. The product of lane `0x8000` with itself
saturates to `0x7FFF`.

A slice read returns the high slice for selector 8, the middle slice
for selector 9, and the low slice for selector 10. Any other selector
returns zero.

## Compute encodings

The compute bit is set. The operation is the low six bits.

| Code | Instruction | Code | Instruction |
|------|-------------|------|-------------|
| `0x00` | VMULF | `0x01` | VMULU |
| `0x02` | VRNDP | `0x03` | VMULQ |
| `0x04` | VMUDL | `0x05` | VMUDM |
| `0x06` | VMUDN | `0x07` | VMUDH |
| `0x08` | VMACF | `0x09` | VMACU |
| `0x0A` | VRNDN | `0x0B` | VMACQ |
| `0x0C` | VMADL | `0x0D` | VMADM |
| `0x0E` | VMADN | `0x0F` | VMADH |
| `0x10` | VADD | `0x11` | VSUB |
| `0x13` | VABS | `0x14` | VADDC |
| `0x15` | VSUBC | `0x1D` | VSAW |
| `0x20` | VLT | `0x21` | VEQ |
| `0x22` | VNE | `0x23` | VGE |
| `0x24` | VCL | `0x25` | VCH |
| `0x26` | VCR | `0x27` | VMRG |
| `0x28` | VAND | `0x29` | VNAND |
| `0x2A` | VOR | `0x2B` | VNOR |
| `0x2C` | VXOR | `0x2D` | VNXOR |
| `0x30` | VRCP | `0x31` | VRCPL |
| `0x32` | VRCPH | `0x33` | VMOV |
| `0x34` | VRSQ | `0x35` | VRSQL |
| `0x36` | VRSQH | `0x37` | VNOP |

Any other compute code stops the run.

With the compute bit clear, sub-operation 0 moves a lane into a scalar
register, 2 reads compare flags, 4 moves a scalar register into a lane,
and 6 writes compare flags. Any other sub-operation stops.

## Load and store encodings

Operation field of a vector load, and the same numbers for a store:

| Code | Instruction | Code | Instruction |
|------|-------------|------|-------------|
| `0` | byte | `1` | short |
| `2` | long (4 bytes) | `3` | double (8 bytes) |
| `4` | quad (16 bytes) | `5` | rest of the quad line |
| `6` | packed |
| `7` | unsigned packed |
| `8` | half-shifted |
| `9` | fourth-shifted |
| `10` | word-strided |
| `11` | transpose of eight registers |

Any other load or store operation stops.

## Fixture

The program loads two vectors from the start of data memory, adds them,
stores the sum at byte 32, and breaks. The lanes are `1` through `8`
and `0x10` through `0x17`. The pinned bytes are the sixteen-byte sum.
The words are written in the test next to the assembly.
