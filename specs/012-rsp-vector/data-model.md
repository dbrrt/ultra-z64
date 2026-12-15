# Data model: RSP Vector

## Vector file

| Field | Rule |
|-------|------|
| v0–v31 | Eight lanes each. A lane is 16 bits. Lane 0 is the first two bytes in data memory. |
| accumulator | Eight lanes of 48 bits, in three 16-bit slices: high, middle, and low. |
| vco, vcc | Eight carry or compare bits in a low half and a high half. |
| vce | Eight extension bits. |
| divin, divout, divdp | The reciprocal input, the last reciprocal result, and whether the input is waiting for its high half. |

At the start of a machine every field is zero.

## Instruction

A vector compute word has the compute bit set. The low six bits name
the operation. The element selector is the next four bits above the
source register. A vector load or store word names the width in the
operation field and the starting byte in the element field.

The contract names which encodings retire.
