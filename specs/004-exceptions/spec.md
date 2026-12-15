# Feature Specification: Exceptions

**Feature Branch**: `004-exceptions`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 004. Coprocessor 0 and exceptions. A system call enters the general vector and ERET returns. Overflow becomes an exception. The timer interrupts when Count reaches Compare. PRId is 0x00000B22. The wave 003 fixture still matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Enter and leave a handler (Priority: P1)

A program executes a system call. Control arrives at the general
exception vector with the system-call code and the return address of
the instruction after the call. The return instruction resumes there.
When the fault was in a delay slot, the return address is the branch
and the branch-delay bit is set.

**Why this priority**: Software cannot start without a working handler.

**Independent Test**: A system call at a known address, a handler that
returns, and a delay-slot address error.

**Acceptance Scenarios**:

1. **Given** a system call, **When** it executes, **Then** the program counter is the general vector, the exception code is the system-call code, and the saved program counter is the next instruction.
2. **Given** that handler executes the return instruction, **When** it completes, **Then** execution resumes at the saved program counter and the exception level is clear.
3. **Given** an address error in a delay slot, **When** the exception is taken, **Then** the saved program counter is the branch and the branch-delay bit is set.

---

### User Story 2 - Keep the destination on overflow (Priority: P1)

An adding instruction that overflows no longer stops the run. It enters
the handler, and the destination register is unchanged.

**Why this priority**: Wave 003 stopped. Programs that catch overflow
need the exception instead.

**Independent Test**: `ADD` of two large positive values with a handler
that records the exception code.

**Acceptance Scenarios**:

1. **Given** an `ADD` that overflows, **When** it executes, **Then** the destination is unchanged and the exception code is overflow.
2. **Given** the wave 003 fixture, **When** it runs for its pinned count, **Then** its registers and memory word still match.

---

### User Story 3 - Take one timer interrupt (Priority: P2)

Count advances by one for each retired instruction. When Count reaches
Compare, the timer bit sets. If the timer is unmasked and interrupts are
enabled, one interrupt is taken.

**Why this priority**: The run wave uses Count as the only clock.

**Independent Test**: Set Compare a few instructions ahead, enable the
timer, and count handler entries.

**Acceptance Scenarios**:

1. **Given** Compare equal to the Count value a short run will reach, and the timer enabled, **When** that run executes, **Then** the handler is entered once with the interrupt code and the timer bit set.
2. **Given** the same run with the master interrupt bit clear, **When** it executes, **Then** the timer bit sets and the handler is not entered.

---

### Edge Cases

- The boot-vector bit selects `0xBFC00380` instead of `0x80000180`.
- A reserved encoding from wave 003 now enters the handler with the reserved-instruction code.
- An unaligned load or store enters with an address-error code and writes nothing.
- A branch in a delay slot still stops the run.
- Reset, bus error, cache error, and watchpoint exceptions are not raised. Writes to those registers still stick.
- Coprocessor 1 with its enable clear raises coprocessor unusable. Coprocessor 2 always does.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The general vector MUST be `0x80000180`, or `0xBFC00380` when the boot-vector bit is set.
- **FR-002**: Taking an exception with the exception level clear MUST save the restart program counter, set the exception code and the branch-delay bit, set the exception level, and transfer to the vector.
- **FR-003**: The return instruction MUST resume at the exception program counter, or at the error program counter when the error level is set, and MUST clear that level.
- **FR-004**: This wave MUST raise interrupt, address error on load, address error on store, system call, break, reserved instruction, coprocessor unusable, overflow, and trap, with the codes in the contract.
- **FR-005**: Count MUST advance by one per retired instruction. Compare MUST set the timer bit when Count reaches it. The interrupt MUST be taken only when the mask and the master enable allow it and no exception level is active.
- **FR-006**: PRId MUST read `0x00000B22`. The contract names the reset values of Status and Config.
- **FR-007**: The wave 003 exit fixture MUST still match.

### Key Entities

- **Coprocessor 0**: The registers in the contract. A write stores the value. PRId ignores writes.
- **Exception**: A code, a restart address, a vector, and the branch-delay bit.
- **Count and Compare**: The model clock and the timer match value.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A system call at a known address is followed by one visit to the general vector and a return to the next instruction.
- **SC-002**: An overflowing add leaves its destination unchanged and reports the overflow code.
- **SC-003**: With the timer enabled, one interrupt is taken as Count reaches Compare. With the master enable clear, the bit sets and no interrupt is taken.
- **SC-004**: The wave 003 fixture's registers and pinned word still match.

## Assumptions

- TLB refill is wave 005. This wave does not raise a TLB exception.
- Floating-point exceptions are wave 006. The coprocessor-unusable case for a disabled FPU is this wave.
- One retired instruction, including a delay slot, advances Count by one. That is the model clock from the constitution.
- NMI and cold reset are not raised here. Boot sets the post-boot Status in wave 007. This wave's reset values apply when a test asks for a reset machine.
