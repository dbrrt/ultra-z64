# Data model: RSP multiply

## Product

| Field | Constraint |
|-------|------------|
| lo | The low 32 bits of the product. |
| hi | The high 32 bits of the product. |
| signed | MULT sign-extends both factors. MULTU does not. |

## Quotient

| Field | Constraint |
|-------|------------|
| lo | The quotient. Toward zero. |
| hi | The remainder. The sign follows the dividend. |
| zero | Divisor 0. A negative signed dividend writes LO 1. Any other dividend writes LO `0xFFFFFFFF`. HI is the dividend. |
| overflow | Signed `0x80000000` divided by `0xFFFFFFFF` writes LO `0x80000000` and HI 0. |

## Shift

| Field | Constraint |
|-------|------------|
| amount | The sa field. rs is ignored, including when it is nonzero. |
| kind | SLL, SRL, or SRA. |
