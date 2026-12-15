# Feature Specification: Integer CPU

**Feature Branch**: `003-integer-cpu`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 003. The VR4300 integer instruction set on the wave 002 bus. Delay slots, likely branches, HI and LO, and link loads and stores. A reserved encoding stops the run. The exit fixture pins registers and one memory word."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Run a counted integer program (Priority: P1)

A caller places a program in RDRAM, sets the program counter, and runs
a fixed number of instructions. The registers and one memory word match
a saved result. A load is visible to the very next instruction.

**Why this priority**: This is the first wave that executes a program.

**Independent Test**: Run the fixture for its pinned instruction count
and compare the integer registers, HI, LO, and the pinned word.

**Acceptance Scenarios**:

1. **Given** the fixture program at a kseg0 address, **When** the caller runs the pinned count, **Then** every integer register, HI, LO, and the pinned memory word match.
2. **Given** a load followed immediately by a use of the loaded register, **When** that pair runs, **Then** the use sees the loaded value.

---

### User Story 2 - Honor delay slots (Priority: P1)

A taken branch executes the instruction after it before the target. A
likely branch that is not taken skips that instruction, even when the
skipped instruction would have faulted.

**Why this priority**: Integer code is wrong if the slot runs at the
wrong time.

**Independent Test**: One taken branch whose slot writes a register,
and one untaken likely branch whose slot is an unaligned load.

**Acceptance Scenarios**:

1. **Given** a taken branch, **When** the slot writes a register, **Then** that write is visible and the next instruction is the target.
2. **Given** an untaken likely branch whose slot would fault, **When** the branch falls through, **Then** the fault does not happen and the slot's destination is unchanged.

---

### User Story 3 - Stop on an encoding this wave does not retire (Priority: P2)

A reserved encoding, a system call, a break, a coprocessor instruction,
or an unaligned access stops the run. The register it would have
written is unchanged.

**Why this priority**: Wave 004 turns these into exceptions. This wave
must not invent an effect for them.

**Independent Test**: Execute one reserved encoding and confirm the
destination and the following instruction did not run.

**Acceptance Scenarios**:

1. **Given** a reserved encoding, **When** it is the next instruction, **Then** the run stops, the destination is unchanged, and the following instruction has not executed.
2. **Given** a link store after an ordinary store, **When** it runs, **Then** the link store fails and memory is unchanged.

---

### Edge Cases

- A branch or jump in a delay slot stops the run. Wave 004 does not redefine that case.
- Division by zero completes. The quotient and remainder are the values in the contract.
- `CACHE` and `SYNC` retire and change no register and no memory.
- Multiply and divide results are read from HI and LO.
- The program counter of a stopped run points at the instruction that stopped it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The caller MUST be able to set the program counter and run a positive instruction count. Delay slots count toward that total.
- **FR-002**: Every integer instruction listed in the contract MUST retire as the VR4300 manual defines, including 64-bit arithmetic, shifts, and loads.
- **FR-003**: A branch or jump MUST execute its delay slot first, then transfer. A likely branch that is not taken MUST skip the slot, and a fault in that slot MUST NOT be raised.
- **FR-004**: A load result MUST be available to the next instruction.
- **FR-005**: A link load MUST record the physical address. A link store MUST succeed only when that record is intact and the address matches. Any other store MUST clear the record.
- **FR-006**: A reserved encoding, a system call, a break, a trap that fires, a coprocessor instruction, and an unaligned memory instruction MUST stop the run without writing the destination.
- **FR-007**: Division by zero MUST complete with the quotient and remainder in the contract. It MUST NOT stop the run.
- **FR-008**: The wave 002 unknown-address pin and the wave 001 header pin MUST still match.

### Key Entities

- **Integer file**: 32 registers. Register 0 reads as zero and ignores writes.
- **HI and LO**: The multiply and divide results.
- **Link**: The physical address recorded by a link load, or none.
- **Run**: A program counter and a remaining instruction count.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the fixture's instruction count, all 32 integer registers, HI, LO, and the pinned memory word match the saved values.
- **SC-002**: The taken branch's delay slot write is visible in the saved registers.
- **SC-003**: The untaken likely branch leaves the faulting slot unexecuted, and the run still completes.
- **SC-004**: A reserved encoding stops with the destination unchanged, and a link store after an ordinary store leaves memory unchanged.

## Assumptions

- The fixture uses kseg0 only, so it does not need the TLB.
- Before wave 004 the core behaves as kernel mode with 64-bit integer operations available. Status bits that change that arrive with exceptions.
- The exit fixture contains only instructions this wave retires. It does not contain a reserved encoding, a system call, or an unaligned access, so wave 004 can turn those stops into exceptions without breaking this pin.
- One instruction is one step. Count is wave 004's register. This wave's budget is an instruction count.
