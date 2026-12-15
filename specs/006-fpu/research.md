# Research: Floating-point unit

## Decision: Reject denormals before the arithmetic

- **Decision**: If an operand or a result is a denormal, set the
  unimplemented cause and, when enabled, take the floating-point
  exception. Do not call the host operation on a denormal operand.
- **Rationale**: n64brew's VR4300 page and the chip manual treat
  denormals as unimplemented. Host IEEE arithmetic would return a
  denormal or a flushed value, which is a different machine.
- **Alternatives considered**: Flush-to-zero. Faster, and wrong for
  software that looks at the unimplemented flag.

## Decision: Host IEEE for the supported cases

- **Decision**: Finite, infinite, and NaN operations that the VR4300
  implements use the host IEEE operation, then the result is checked
  for a denormal.
- **Rationale**: Zig 0.16 exposes IEEE-754 operations. Reimplementing
  them would risk a second, quieter bug. The pin is the bit pattern.
- **Alternatives considered**: A software float written from scratch.
  It would need its own specification and would duplicate the standard
  library.

## Decision: FCR0 is `0x00000B00`

- **Decision**: The implementation register reads `0x00000B00`.
- **Rationale**: n64brew records implementation `0x0B` and revision
  `0x00` for retail units and the iQue.
- **Alternatives considered**: Copying PRId's revision into FCR0.
  The two registers are not the same value on hardware.
