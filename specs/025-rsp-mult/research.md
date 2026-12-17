# Research: RSP multiply

## Decision: The 32-bit division table from the integer core

**Rationale**: The roadmap says division by zero completes and writes
the quotient and remainder the contract names. The integer core already
names that table. On this 32-bit file, LO and HI are 32 bits, so the
all-ones quotient is `0xFFFFFFFF` and is not sign-extended into a
64-bit register. A negative dividend divided by zero writes LO 1.

**Alternatives considered**: Stopping on a zero divisor would halt the
program the wave is meant to let run. Using the host trap for the
unrepresentable quotient `0x80000000 / −1` would abort the test. That
case writes LO `0x80000000` and HI 0, which is the integer core's rule
narrowed to 32 bits.

## Decision: rs is ignored on SLL, SRL, and SRA

**Rationale**: The scalar wave stopped when rs was nonzero because the
encoding was not yet named. The shift amount is the sa field. A stale
rs is what a real program leaves behind. The result matches rs zero.

**Alternatives considered**: Treating a nonzero rs as a variable shift
would duplicate SLLV. Stopping remains the rule for an encoding this
wave does not name.
