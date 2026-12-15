# Research: Integer CPU

## Decision: Kernel 64-bit integers until Status exists

- **Decision**: Until wave 004, every integer operation uses the 64-bit
  forms the manual defines for kernel mode with 64-bit operations
  enabled. The fixture programs are written for that mode.
- **Rationale**: Status does not exist yet. Guessing a 32-bit mode would
  make `LD` and `DADDU` illegal in the wave that introduces them.
- **Alternatives considered**: Rejecting all 64-bit opcodes until
  coprocessor 0. That splits the integer core across two waves and
  leaves no place for `LD`.

## Decision: Division by zero follows the R4000 table

- **Decision**: A zero divisor does not stop the run. Signed `DIV` and
  `DDIV`: if the dividend is negative, LO is 1; otherwise LO is all
  ones. Unsigned `DIVU` and `DDIVU`: LO is all ones. HI is the dividend
  in every case. Width is 32 bits for `DIV`/`DIVU` and 64 bits for
  `DDIV`/`DDIVU`, sign-extended into the register as the manual requires
  for the 32-bit forms.
- **Rationale**: The VR4300 manual marks the result undefined and does
  not trap. The R4000 microarchitecture, which this CPU follows, defines
  the table above. Pinning it keeps principle II.
- **Alternatives considered**: Stopping the run. Real programs probe
  this and continue. Leaving the previous HI and LO. That hides the
  instruction.

## Decision: CACHE and SYNC retire

- **Decision**: Both complete. No register and no memory byte changes.
- **Rationale**: The model has one thread and no cache tags. The
  instructions exist so programs that flush a line still run. This is a
  defined instruction, not a reserved encoding skipped in silence.
  Cache tags are unscheduled and would amend this decision.
- **Alternatives considered**: Stopping on `CACHE`. Homebrew and SDK
  startup both emit it.

## Decision: A branch in a delay slot always stops

- **Decision**: The run stops. Wave 004 does not turn this into a
  reserved-instruction exception.
- **Rationale**: The manual calls the result undefined. An exception
  would be a guess at a handler. Stopping is stable across both waves,
  so a pin can exist if a later test wants one. The exit fixture does
  not contain this case.
- **Alternatives considered**: Raising a reserved-instruction exception
  in wave 004. That invents a defined result for an undefined case.

## Decision: No load delay

- **Decision**: The instruction after a load sees the new value.
- **Rationale**: The load delay slot is a MIPS I rule. The VR4300 is
  MIPS III and interlocks.
- **Alternatives considered**: Inserting a MIPS I bubble. That would
  break compiled N64 code.
