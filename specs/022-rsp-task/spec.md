# Feature Specification: RSP task

**Feature Branch**: `022-rsp-task`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 022. The CPU writes a scalar program, clears halt, and waits for break. The program adds two data-memory words, stores the sum, and breaks. The main processor sees the sum and the RSP interrupt. No display list runs."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See the sum and the break (Priority: P1)

The main processor writes 2 and 3 into data memory and writes the five
scalar instructions into instruction memory. It clears halt with
interrupt-on-break set, then waits until break. The stored sum is 5.
The RSP interrupt bit is set. The main processor is not stopped.

**Why this priority**: Until the main processor can start the RSP and
read the result, a later frame cannot be drawn by that program.

**Independent Test**: Run the five-instruction add from the main
processor and read the stored word.

**Acceptance Scenarios**:

1. **Given** data words 2 and 3 and the five scalar instructions, **When** the main processor clears halt and waits for break, **Then** the stored word is 5, break is set, and the RSP interrupt bit is set.
2. **Given** the same program on a fresh machine, **When** it runs again, **Then** the stored word is 5 again.
3. **Given** that run, **When** it finishes, **Then** the main processor is not stopped and no display-processor command was traced.

---

### User Story 2 - Keep the vector sum (Priority: P1)

The vector sum from the vector wave still matches. This task does not
run a display list and does not execute a vector instruction.

**Why this priority**: The scalar task shares the RSP with the vector
unit. The earlier pin must survive.

**Independent Test**: Run the vector-wave sum after this wave's tests.

**Acceptance Scenarios**:

1. **Given** the vector-wave fixture, **When** its test runs, **Then** the pinned sum still matches.
2. **Given** the scalar task, **When** it breaks, **Then** the display-processor trace is empty.

---

### Edge Cases

- The RSP starts halted. Stores into data memory and instruction memory complete before halt is cleared.
- Clearing halt is status bit 0. Interrupt-on-break is status bit 8. The value written is `0x101`. Break then sets status bit 1 and MIPS-interface pending bit 0.
- While the RSP is not halted, one retired main-processor instruction retires one RSP instruction. The wait polls status until the break bit is set. A read of the program counter while running is not used.
- The five words are `0x8C010000`, `0x8C020004`, `0x00221821`, `0xAC030008`, and `0x0000000D`. They load the two words, add them, store the sum at the next word, and break.
- No display list is written. The timer is the Count register and advances once per retired main-processor instruction, as it already does.
- The wave 003 pin and physical `0x04900000` still match.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The main processor MUST be able to write the five scalar words and the data words 2 and 3, clear halt, and observe the stored sum 5 after break.
- **FR-002**: Break with interrupt-on-break MUST set the RSP interrupt bit. The main processor MUST NOT stop.
- **FR-003**: A second run MUST store 5 again. The vector-wave sum MUST still match. No display-processor command MUST be traced.

### Key Entities

- **Scalar task**: Two data words, five instruction words, and the stored sum.
- **Break**: Halt, the broke bit, and the RSP interrupt bit.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The stored word is 5. A second run stores 5.
- **SC-002**: The RSP interrupt bit is set and the main processor is not stopped.
- **SC-003**: The display-processor trace is empty. The vector-wave sum still matches.

## Assumptions

- The program is the wave 011 scalar pin, started by the main processor rather than by a direct RSP call.
- The wait is a poll of the status register. It does not read the wall clock.
