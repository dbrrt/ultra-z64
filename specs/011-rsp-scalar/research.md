# Research: RSP Scalar

## Decision: Scalar interpreter, vector encodings stop

**Rationale**: The CPU-core page lists the opcodes the scalar unit does
not implement and says standard MIPS documentation covers the rest.
Wave 012 owns COP2, LWC2, and SWC2. Executing those as a nearby scalar
opcode would violate principle I.

**Alternatives considered**: Treating vector encodings as no-ops would
hide programs that reached this wave too early. A high-level microcode
path is unscheduled and forbidden.

## Decision: Data accesses stay in DMEM and may be misaligned

**Rationale**: The CPU-core page says every scalar load and store uses
the low 12 bits, ignores the rest, and reads the bytes at that address
even when it is not aligned. Instruction fetch uses IMEM. The program
counter is 12 bits and wraps from `0xFFC` to `0x000`.

**Alternatives considered**: Routing bit 12 to IMEM matches some older
notes and contradicts the page. Forcing alignment would reject loads
the page allows.

## Decision: Add and subtract wrap

**Rationale**: The page says the RSP has no traps and no overflow
exception. ADD and SUB therefore produce the same 32-bit result as
ADDU and SUBU.

**Alternatives considered**: Stopping on signed overflow would invent
an exception the processor does not have.

## Decision: A transfer finishes inside the length write

**Rationale**: The interface page defines row length, row count, and
skip, and says the engine completes before software observes it as
busy only for a short time. This player already finishes the
parallel-interface transfer inside the store. Doing the same here
keeps two calls with the same bytes identical and leaves the full and
busy flags clear, which is the observable state after completion.
Address and length writes stay pending until the length write, and a
read meanwhile returns the previous transfer, as the page describes.

**Alternatives considered**: Modeling double-buffering and the
62.5 MHz overlap would need a cycle clock. Principle II forbids a wall
clock, and this wave's clock is one scalar instruction per retired
main instruction.

## Decision: One scalar instruction per retired main instruction

**Rationale**: The RSP and the main processor run together. Count
remains one per retired main instruction. Stepping the RSP only when
it is not halted leaves the wave 003 and wave 010 fixtures unchanged,
because reset leaves the RSP halted and boot does not clear that flag.

**Alternatives considered**: A separate unbounded RSP thread would
race the fixture. Stepping only when a test asks would leave `ultra64
run` unable to reach later RSP waves.

## Decision: Single-step follows the documented intent

**Rationale**: The interface page says single-step runs one opcode and
then halts, and then describes hardware defects. Those defects are not
part of the instruction. This wave halts after one opcode, and a
control-register move in that opcode still completes.

**Alternatives considered**: Reproducing the broken branch and lost
writeback would make the mode fail its own description.

## Decision: SP_PC while running stops the run

**Rationale**: The page says a read returns garbage and a write makes
the core misbehave. Principle III rejects an undefined value. The run
stops and the register is unchanged.

**Alternatives considered**: Returning the real program counter while
running would hide a programming error the page calls undefined.
