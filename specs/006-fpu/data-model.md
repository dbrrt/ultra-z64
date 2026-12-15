# Data model: Floating-point unit

## File

| Field | Rule |
|-------|------|
| f0–f31 | 64-bit storage. FR clear pairs them. FR set uses each as a double. |
| fir | Constant `0x00000B00`. |
| fcsr | Rounding, flags, enables, cause, condition bit. |
| fr | Status bit 26 from coprocessor 0. |

## Operation

An instruction names a format (single, double, word, long), the
sources, and the destination. A denormal source completes as
unimplemented and does not write the destination. A supported operation
writes the destination and updates the flags.

## Condition

One bit. Compares write it. `BC1T` and `BC1F` read it. Likely forms
nullify the delay slot when the condition disagrees with the branch.
