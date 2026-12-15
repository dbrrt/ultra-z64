# Feature Specification: RSP Scalar

**Feature Branch**: `011-rsp-scalar`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 011. RSP DMEM, IMEM, and the scalar instruction set. The vector unit is the next wave."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See DMEM, IMEM, and a scalar sum (Priority: P1)

A caller writes two numbers into data memory and a short program into
instruction memory, starts the processor at the first word, and retires
a fixed number of scalar instructions. The program adds the two numbers,
stores the sum, and breaks. The sum, the halted flag, and the broke flag
match a second run of the same bytes.

**Why this priority**: This is the wave's exit. Data memory, instruction
memory, and the scalar unit have to agree.

**Independent Test**: Run the fixture for its pinned instruction count
and compare the stored sum and the two flags.

**Acceptance Scenarios**:

1. **Given** the fixture program and the two data words, **When** the caller retires the pinned count, **Then** the stored sum, the halted flag, and the broke flag match.
2. **Given** a second run with the same bytes and the same count, **When** it finishes, **Then** the sum and the flags match the first run.
3. **Given** a word written by the main processor into data memory and another written into instruction memory, **When** each is read back, **Then** both words match what was written.

---

### User Story 2 - Honor the scalar rules that differ from the main processor (Priority: P1)

A taken branch executes the instruction after it, then goes to the
target. A branch in that following instruction stops the run. A missing
opcode and a vector opcode stop without writing a destination. An add
that overflows wraps and does not stop. Data loads and stores use only
data memory, including an address the main processor would reject as
misaligned.

**Why this priority**: Scalar code is wrong if a delay slot, a wrap, or
a data address follows the main processor's rules instead.

**Independent Test**: One taken branch whose slot writes a register, one
branch placed in a delay slot, one reserved word, one vector word, one
wrapping add, and one misaligned data load.

**Acceptance Scenarios**:

1. **Given** a taken branch, **When** the slot writes a register, **Then** that write is visible and the next instruction is the target.
2. **Given** a branch or jump in a delay slot, **When** that slot is reached, **Then** the run stops and the slot's destination is unchanged.
3. **Given** a missing opcode or a vector opcode, **When** it is next, **Then** the run stops, the destination is unchanged, and the following instruction has not executed.
4. **Given** an add whose mathematical sum does not fit in 32 bits, **When** it retires, **Then** the stored result is the low 32 bits and the run continues.
5. **Given** a 32-bit load at a data address that is not a multiple of 4, **When** it retires, **Then** the register receives the four bytes that start at that address.

---

### User Story 3 - Move bytes and signal the main processor (Priority: P2)

A caller programs a transfer between main memory and either data memory
or instruction memory. The bytes are present when the length write
returns. A transfer with two rows leaves a gap of the requested skip in
main memory and no gap in the RSP memory. Reading the semaphore returns
its previous value and then leaves it set. A break with interrupt-on-break
set raises the RSP interrupt. While a run of the main processor is in
progress and this processor is not halted, one scalar instruction retires
for each instruction the main processor retires.

**Why this priority**: Games move microcode with the transfer and wait
on the break interrupt. The scalar unit is idle unless the run advances it.

**Independent Test**: One eight-byte round trip, one two-row transfer
with a skip, one semaphore acquire and release, one break that sets the
RSP interrupt, and one main-processor run that retires four instructions
while this processor is running.

**Acceptance Scenarios**:

1. **Given** eight bytes in main memory, **When** the caller writes the read-length register, **Then** those bytes are in the selected memory before the write returns, and a later write-length puts them back.
2. **Given** a two-row transfer with a skip, **When** it finishes, **Then** main memory has the gap and the RSP memory does not.
3. **Given** a clear semaphore, **When** it is read, **Then** the read returns clear and a second read returns set. **When** it is written clear, **Then** the next read returns clear.
4. **Given** interrupt-on-break set, **When** break retires, **Then** the RSP interrupt bit is set and the main processor has not stopped.
5. **Given** this processor is not halted, **When** the main processor retires four instructions, **Then** this processor has retired four scalar instructions, in order, after each main instruction.

---

### Edge Cases

- The program counter is twelve bits. The instruction at the last word is followed by the instruction at the first word. Branch and jump targets keep only those twelve bits, and the low two bits of a target are zero.
- Register 0 reads as zero and ignores writes.
- A delay slot counts toward the instruction budget. A halted processor retires nothing, so a budget does not unblock it.
- Break stops this processor only. It does not stop the main processor.
- Writing both the set and the clear of one status flag in the same write leaves that flag as it was.
- A transfer that would read or write outside main memory fails before any byte of that transfer is written.
- A transfer that reaches the end of data memory or instruction memory continues at the first byte of that same memory. It does not cross into the other one.
- Reading or writing the program-counter register while this processor is running stops the run and changes nothing.
- The single-step flag halts this processor after one instruction. The known hardware defects of that mode are not reproduced.
- The wave 003 pin and the wave 010 rectangle still match. The unknown address from wave 002 still errors.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The main processor MUST be able to read and write the 4 KiB data memory at `0x04000000` through `0x04000FFF` and the 4 KiB instruction memory at `0x04001000` through `0x04001FFF`. Accesses are big-endian, naturally aligned, and use the widths already defined for the bus. A misaligned access by the main processor MUST fault and write nothing.
- **FR-002**: The named registers in the contract MUST be readable and writable at the addresses the contract lists. Any other address in those windows, and any address no earlier wave maps, MUST be an error that names the address and writes nothing. Physical `0x04900000` MUST still be that error.
- **FR-003**: The scalar file MUST contain 32 registers of 32 bits. Register 0 MUST read as zero and ignore writes. At the start of a machine the processor MUST be halted, the program counter MUST be zero, the scalar registers MUST be zero, and both memories MUST be zero.
- **FR-004**: While halted, the caller MUST be able to set the program counter. Clearing the halt flag MUST start retirement at that counter. A call that retires a positive count MUST stop after that many scalar instructions, and delay slots MUST count. A halted processor MUST retire none of them.
- **FR-005**: Every scalar instruction listed in the contract MUST retire as that contract defines. A scalar load or store MUST use the low 12 bits of its address, MUST touch data memory only, MUST allow a misaligned address, and MUST wrap inside that 4 KiB. Instruction fetch MUST use instruction memory. The program counter MUST wrap from the last word to the first.
- **FR-006**: A branch or jump MUST execute its delay slot, then transfer. A branch or jump in a delay slot MUST stop the run with that slot's destination unchanged. Likely branches are missing opcodes.
- **FR-007**: A missing opcode and a vector opcode MUST stop the run without writing the destination and without executing the following instruction. Add and subtract MUST wrap modulo 2^32 and MUST NOT stop.
- **FR-008**: Break MUST halt this processor and set the broke flag. It MUST NOT stop the main processor. When interrupt-on-break is set, break MUST set the RSP interrupt bit.
- **FR-009**: Status, the semaphore, the transfer registers, and the program counter MUST follow the contract. A length write MUST finish the transfer before it returns. A transfer that would touch an address outside main memory MUST fail and write nothing. After a successful transfer the busy and full flags MUST read clear.
- **FR-010**: Each retired main-processor instruction MUST retire one scalar instruction when this processor is not halted. The main instruction MUST complete first. Count MUST still advance only for the main processor. The wave 003 pin and the wave 010 rectangle MUST still match.

### Key Entities

- **Data memory**: 4 KiB. Scalar loads and stores use only this memory. The main processor and a transfer can also write it.
- **Instruction memory**: 4 KiB. Fetches use this memory. The main processor and a transfer can also write it.
- **Scalar file**: 32 registers of 32 bits. Register 0 is always zero.
- **Program counter**: The twelve-bit address of the next scalar instruction.
- **Status**: Halted, broke, interrupt-on-break, single-step, the eight signal flags, and the transfer flags.
- **Transfer**: A row count, a row length, and a skip, between main memory and one of the two RSP memories.
- **Semaphore**: One bit. A read returns it and then sets it.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The fixture stores the pinned sum, halted and broke are set, and a second run with the same bytes stores the same sum.
- **SC-002**: The taken branch's delay-slot write is visible. A branch in a delay slot stops with the destination unchanged. A missing opcode and a vector opcode do the same. A wrapping add stores the low 32 bits and continues.
- **SC-003**: The eight-byte round trip matches, the two-row transfer leaves the skip only in main memory, and a transfer aimed outside main memory writes nothing.
- **SC-004**: The semaphore read returns clear and leaves it set. Break with interrupt-on-break set raises the RSP interrupt without stopping the main processor.
- **SC-005**: Four retired main-processor instructions retire four scalar instructions when this processor is running. The wave 003 pin and the wave 010 rectangle still match.

## Assumptions

- The vector unit, including vector loads, vector stores, and moves to and from the vector registers, is wave 012. This wave stops on those encodings.
- One scalar instruction retires completely before the next. Pipeline overlap between the scalar unit and the vector unit is not modeled, because the vector unit is not in this wave.
- The documented single-step defects are not reproduced. Single-step halts after one instruction, and a move to or from a control register in that instruction still completes.
- A transfer finishes inside the length write, as the parallel-interface transfer already does. A second transfer is never waiting, so the full flag stays clear. This is the model. It is not a measurement of the board's transfer rate.
- Add and subtract wrap because this processor has no overflow exception.
- Scalar loads and stores never see instruction memory. The main processor and a transfer do.
- The RSP clock inside a run is one scalar instruction per retired main-processor instruction. It is not a claim of 62.5 MHz.
- The input/output-busy status bit stays clear. The interface page marks that bit as unverified.
- Reading the program counter while this processor is running does not return an undefined value. That read, and a write in the same situation, stop the run.
- Cold boot does not clear the halt flag.
- The fixture program contains only instructions this wave retires.
