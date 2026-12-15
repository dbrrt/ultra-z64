# Feature Specification: Floating-point unit

**Feature Branch**: `006-fpu`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 006. The VR4300 floating-point unit. Doubles, compares, branches, and a denormal that raises unimplemented. The implementation register reads 0x00000B00."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Compute a double (Priority: P1)

A program adds and divides doubles and compares the register bits to a
saved pattern, including one quiet NaN result.

**Why this priority**: Games use the FPU for positions and matrices.
The bit pattern is the observable result.

**Independent Test**: Run the pinned double add, double divide, and
quiet-NaN case.

**Acceptance Scenarios**:

1. **Given** two finite doubles, **When** the program adds them and divides them, **Then** the register bits match the saved patterns.
2. **Given** a quiet NaN operand, **When** the program adds it to a finite double, **Then** the result bits match the saved NaN.

---

### User Story 2 - Branch on a compare (Priority: P1)

A compare sets the condition bit. A true branch executes its delay
slot and the target. A false likely branch skips the slot.

**Why this priority**: Floating-point branches have the same delay-slot
rules as integer branches.

**Independent Test**: One true `BC1T` and one false `BC1FL`.

**Acceptance Scenarios**:

1. **Given** a compare that is true, **When** `BC1T` runs, **Then** the delay slot runs and the next instruction is the target.
2. **Given** a compare that is false, **When** `BC1FL` runs, **Then** the slot does not run.

---

### User Story 3 - Reject a denormal (Priority: P1)

A denormal operand raises the unimplemented operation. The core does
not flush it to zero and does not return a guessed finite result.

**Why this priority**: The VR4300 does not compute denormals. A flush
would be a different machine.

**Independent Test**: Add a denormal to 1.0 with the unimplemented
enable set.

**Acceptance Scenarios**:

1. **Given** a denormal operand and the unimplemented enable set, **When** the add executes, **Then** control enters the floating-point exception and the destination is unchanged.
2. **Given** coprocessor 1 disabled, **When** any floating-point instruction executes, **Then** the result is coprocessor unusable.

---

### Edge Cases

- With FR clear, an odd single is the high half of the even double. With FR set, each register is its own double. The boot value of FR is set in wave 007. This wave accepts both.
- Rounding follows the mode in the control register. The default is round to nearest, ties to even.
- Square root of a negative number raises invalid.
- A floating-point instruction in a delay slot of an integer branch follows the integer delay-slot rule.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The implementation register MUST read `0x00000B00`.
- **FR-002**: Add, subtract, multiply, divide, square root, absolute value, move, and negate MUST be available in single and double precision.
- **FR-003**: Conversions among single, double, 32-bit integer, and 64-bit integer MUST include truncating, ceiling, floor, and round-to-integer forms.
- **FR-004**: Compares and the true and false branches, including likely forms, MUST honor delay slots.
- **FR-005**: A denormal operand or a denormal result MUST raise unimplemented. The core MUST NOT substitute zero.
- **FR-006**: Loads, stores, and moves between the integer file and the floating-point file MUST use the bus and the integer registers already defined.
- **FR-007**: The wave 003 fixture MUST still match.

### Key Entities

- **Floating-point file**: 32 registers, interpreted with the FR bit.
- **Control register**: Rounding mode, flags, enables, and cause.
- **Condition**: The bit a floating-point branch reads.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The pinned add, divide, and quiet NaN match bit for bit.
- **SC-002**: A true branch runs its delay slot, and a false likely branch skips its slot.
- **SC-003**: A denormal add enters the unimplemented handler with the destination unchanged.
- **SC-004**: The wave 003 pin still matches.

## Assumptions

- IEEE 754 operations that the VR4300 implements in hardware are the ones listed. Anything the chip treats as unimplemented raises that exception.
- The fixture's expected bits are computed when the wave is implemented and then checked in. A later change to those bits is a failing test, not a regenerated pin.
- Exception delivery uses the wave 004 general vector and the floating-point code.
