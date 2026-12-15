# Contract: Floating-point instructions

## Registers

FIR reads `0x00000B00` and ignores writes. FCSR rounding modes are the
two bits the manual defines: nearest even, toward zero, toward plus
infinity, toward minus infinity. Reset FCSR is zero, which is nearest
even and all flags clear.

## Formats

Single, double, 32-bit integer, and 64-bit integer. With FR clear, a
single written to an odd register occupies the high half of that pair.
With FR set, odd and even registers are independent.

## Operations

Each of these exists in `.S` and `.D` unless noted:

- ADD, SUB, MUL, DIV, SQRT, ABS, MOV, NEG
- CVT.S, CVT.D, CVT.W, CVT.L
- ROUND.W, TRUNC.W, CEIL.W, FLOOR.W
- ROUND.L, TRUNC.L, CEIL.L, FLOOR.L
- C.F, C.UN, C.EQ, C.UEQ, C.OLT, C.ULT, C.OLE, C.ULE, C.SF, C.NGLE,
  C.SEQ, C.NGL, C.LT, C.NGE, C.LE, C.NGT

Branches: BC1T, BC1F, BC1TL, BC1FL, with the delay-slot rule from wave
003.

Moves: MFC1, DMFC1, MTC1, DMTC1, CFC1, CTC1.
Memory: LWC1, SWC1, LDC1, SDC1, through the bus.

CFC1 and CTC1 accept FIR and FCSR only. Another control number stops
as a reserved instruction.

## Denormals

A denormal operand or a denormal result sets the unimplemented cause
bit and does not write the destination. If the unimplemented enable is
set, the general exception vector is taken with ExcCode 15. If the
enable is clear, the instruction completes without writing the
destination and the flag stays set.

## Invalid

Square root of a negative, and a conversion that cannot represent the
value in the destination integer, set the invalid flag. With the
invalid enable set, the floating-point exception is taken.

## Fixture bits

The test uses round to nearest even.

| Case | Result bits |
|------|-------------|
| 1.0 + 2.0, double | `0x4008000000000000` |
| 1.0 / 2.0, double | `0x3FE0000000000000` |
| quiet NaN added to 1.0 | the saved quiet NaN bits written in the test |

The quiet-NaN payload is whatever the host operation returns on the
first implementation run, then that exact pattern is the pin. Changing
it later fails the test.
