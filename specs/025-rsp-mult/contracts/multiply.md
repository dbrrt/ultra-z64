# Contract: RSP multiply

HI and LO are 32 bits. They start at 0. A move into register 0 changes
neither HI nor LO nor register 0.

## Product

| Instruction | Factors | LO | HI |
|-------------|---------|----|----|
| MULT | 7, −3 | `0xFFFFFFEB` | `0xFFFFFFFF` |
| MULTU | `0x80000000`, 2 | 0 | 1 |

## Quotient

| Instruction | Dividend | Divisor | LO | HI |
|-------------|----------|---------|----|----|
| DIV | 20 | 3 | 6 | 2 |
| DIV | −1 | 0 | 1 | `0xFFFFFFFF` |
| DIV | `0x80000000` | `0xFFFFFFFF` | `0x80000000` | 0 |
| DIVU | 5 | 0 | `0xFFFFFFFF` | 5 |

A signed quotient truncates toward zero. The remainder takes the sign
of the dividend.

## Shift

SLL of 1 by 4 writes 16 when rs is 1 and when rs is 0. SRL and SRA
with a nonzero rs retire the same way: rs is ignored.

The wave 011 sum is still 5.
