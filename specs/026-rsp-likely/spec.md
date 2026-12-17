# Feature Specification: RSP likely branch

**Feature Branch**: `026-rsp-likely`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 026. RSP likely branches. An untaken delay slot is skipped."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Skip an untaken slot (Priority: P1)

A taken likely branch runs its delay slot. An untaken likely branch
skips a slot that would have stopped the run. The following instruction
runs, and the run is not stopped.

**Why this priority**: A display-list program uses likely branches
around the stores that build a command. An untaken one must not execute
the slot.

**Independent Test**: Run a taken BEQL and an untaken BEQL whose slot is a branch.

**Acceptance Scenarios**:

1. **Given** a taken BEQL whose slot writes 7, **When** the program breaks, **Then** the register is 7 and the run is not stopped.
2. **Given** an untaken BEQL whose slot is a branch, **When** the next instruction writes 9, **Then** the register is 9 and the run is not stopped.
3. **Given** the wave 011 delay-slot program, **When** it runs, **Then** the slot still writes 7.

---

### User Story 2 - The link is written either way (Priority: P1)

BLTZALL and BGEZALL write the link when the branch is taken and when
it is not. An untaken one still skips the slot.

**Why this priority**: The link is the return address. Skipping the
slot must not skip the link.

**Independent Test**: Run an untaken BLTZALL and read the link.

**Acceptance Scenarios**:

1. **Given** a positive register and BLTZALL, **When** the branch is not taken, **Then** the link is 8 and the slot does not run.
2. **Given** that program, **When** it breaks, **Then** the run is not stopped.

---

### Edge Cases

- A branch in a delay slot that does run still stops the run.
- BEQL, BNEL, BLEZL, BGTZL, BLTZL, and BGEZL are the likely forms. BLTZALL and BGEZALL are the link forms.
- The skipped slot consumes one retired instruction and does not execute.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A taken likely branch MUST run its delay slot. An untaken one MUST skip the slot.
- **FR-002**: A faulting or branching instruction in a skipped slot MUST NOT run and MUST NOT stop the run.
- **FR-003**: BLTZALL and BGEZALL MUST write the link whether or not the branch is taken.
- **FR-004**: A branch that does run inside a delay slot MUST still stop the run. The wave 011 delay-slot pin MUST still match.

### Key Entities

- **Likely branch**: A branch that executes the delay slot only when the branch is taken.
- **Link**: The address of the instruction after the delay slot.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A taken slot writes 7. An untaken slot does not stop the run, and the next instruction writes 9.
- **SC-002**: An untaken BLTZALL leaves the link at 8.
- **SC-003**: The wave 011 taken branch still writes 7.

## Assumptions

- The link value is the address eight bytes after the branch, wrapped to 12 bits.
- There is no annulled-slot exception. The slot is simply not executed.
