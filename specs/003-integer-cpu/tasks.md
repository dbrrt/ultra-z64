---
description: "Tasks for the integer CPU"
---

# Tasks: Integer CPU

**Input**: Design documents from `/specs/003-integer-cpu/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/integer.md, quickstart.md, `.specify/memory/constitution.md`

**Tests**: Required. `plan.md` sets the gate to `zig build test`. Tests are `test` blocks in `src/cpu.zig`. There is no `tests/` tree. Wave 001 and 002 tests stay where they are.

**Organization**: Tasks are grouped by user story. This wave interprets the VR4300 integer set on the wave 002 bus. No new command.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US3`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

Repository root, from `plan.md`:

```text
src/cpu.zig
src/machine.zig
src/root.zig
```

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The interpreter is part of the `ultra64` module

- [X] T001 Create `src/cpu.zig`, reference it from `src/root.zig`, and add a `Cpu` field on `Machine` in `src/machine.zig`, so `zig build test` still runs the wave 001 and 002 tests (`specs/003-integer-cpu/plan.md` Source Code)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: A program counter, a budget, and a stop. No integer opcode retires until this exists.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T002 Add a failing `test` block in `src/cpu.zig` that a zero `Run.count` leaves `Integer file.pc` unchanged, and that a word the contract does not list sets `Run.stopped` with `Integer file.pc` on that word and the following instruction unexecuted (`specs/003-integer-cpu/spec.md` FR-001, FR-006)
- [X] T003 Implement `Cpu` and `Cpu.run` in `src/cpu.zig` so T002 passes. Store `data-model.md` `Integer file.r0–r31`, `Integer file.hi`, `Integer file.lo`, `Integer file.pc`, `Integer file.link`, and `Integer file.delay`, plus `data-model.md` `Run.count` and `Run.stopped`. Fetch the `data-model.md` Instruction as a big-endian word at `Integer file.pc`. An encoding absent from `contracts/integer.md` stops, writes no register, and clears `Integer file.link` (depends on T001, T002)

**Checkpoint**: A zero budget is a success. A reserved word stops on itself.

---

## Phase 3: User Story 1 - Run a counted integer program (Priority: P1) 🎯 MVP

**Goal**: Straight-line integer code retires. A load is visible to the next instruction. Multiply and divide write HI and LO.

**Independent Test**: A straight-line program pins the integer registers, HI, LO, and one stored word, and the instruction after a load uses the loaded value (`specs/003-integer-cpu/spec.md` User Story 1).

### Tests for User Story 1

- [X] T004 [US1] Add failing `test` blocks in `src/cpu.zig` for register 0, ALU and shifts, a load used by the next instruction, multiply and divide, division by zero, signed overflow, and big-endian partial loads and stores (`specs/003-integer-cpu/contracts/integer.md` SPECIAL, Other opcodes, Division by zero, Overflow)

### Implementation for User Story 1

- [X] T005 [US1] Retire the non-branch, non-link encodings in `src/cpu.zig` so T004 passes. `Integer file.r0–r31` reads r0 as 0 and discards writes to it. 32-bit results are sign-extended. `Integer file.hi` and `Integer file.lo` take the multiply and divide results, including the division-by-zero table. Signed overflow stops with the destination unchanged. `CACHE` and `SYNC` retire with no register and no memory change. The 64-by-64 product is schoolbook `multiply128` in this file (depends on T003, T004)

**Checkpoint**: A load's value is used by the next instruction. Division by zero does not stop.

---

## Phase 4: User Story 2 - Honor delay slots (Priority: P1)

**Goal**: A taken branch runs its slot, then the target. An untaken likely branch skips the slot.

**Independent Test**: A taken branch whose slot writes a register, and an untaken likely branch whose slot is an unaligned load (`specs/003-integer-cpu/spec.md` User Story 2).

### Tests for User Story 2

- [X] T006 [US2] Add failing `test` blocks in `src/cpu.zig` for a taken branch, an untaken likely branch with an unaligned load in the slot, a branch fetched as a slot, and `JAL` (`specs/003-integer-cpu/contracts/integer.md` Delay slot)

### Implementation for User Story 2

- [X] T007 [US2] Implement branches and jumps in `src/cpu.zig` so T006 passes. The slot is `Integer file.delay` and retires before the target. A likely branch that is not taken consumes one `Run.count` and does not execute the slot. A branch or jump fetched as a slot stops. `JAL`, `JALR`, `BLTZAL`, and `BGEZAL` (and their likely forms) write the return address before the slot (depends on T005, T006)

**Checkpoint**: The taken slot's write is visible. The untaken likely slot does not fault.

---

## Phase 5: User Story 3 - Stop on an encoding this wave does not retire (Priority: P2)

**Goal**: Reserved encodings, system calls, breaks, coprocessor instructions, firing traps, and unaligned accesses stop. A link store fails after an ordinary store.

**Independent Test**: One reserved encoding leaves its destination unchanged, and a link store after an ordinary store leaves memory unchanged (`specs/003-integer-cpu/spec.md` User Story 3).

### Tests for User Story 3

- [X] T008 [US3] Add failing `test` blocks in `src/cpu.zig` for a reserved encoding, `SYSCALL`, `BREAK`, a coprocessor word, an unaligned load, an unmapped load, a trap that fires, a trap that does not, a successful link store, and a link store after an ordinary store (`specs/003-integer-cpu/spec.md` FR-005, FR-006, SC-004)

### Implementation for User Story 3

- [X] T009 [US3] Implement `Integer file.link` and the stopping encodings in `src/cpu.zig` so T008 passes. `LL` and `LLD` record the physical address. `SC` and `SCD` store and write 1 only when the link is that address; otherwise they write 0 and do not store. Any other store clears the link. A stopped instruction clears the link and does not write its destination. A firing trap stops; a trap that is not taken retires and changes nothing (depends on T007, T008)

**Checkpoint**: The reserved word stops on itself. The failed link store does not write memory.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: The contract fixture and the earlier waves

- [X] T010 Add the exit fixture `test` in `src/cpu.zig`: the program at virtual `0x80001000` includes a taken branch with a slot write, an untaken likely branch whose slot is an unaligned load, a multiply, a divide, a 64-bit load and store, and a failed link store. After its retired count, the 32 registers, HI, LO, and the word at physical `0x1000` match (`specs/003-integer-cpu/contracts/integer.md` Fixture, `specs/003-integer-cpu/quickstart.md`)
- [X] T011 Run `zig build test` from `specs/003-integer-cpu/quickstart.md` and confirm the wave 001 and 002 tests still pass

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies
- **Foundational (Phase 2)**: Depends on Setup. Blocks every story
- **User Story 1 (Phase 3)**: Depends on Foundational
- **User Story 2 (Phase 4)**: Depends on User Story 1. Branches reuse the same retire path
- **User Story 3 (Phase 5)**: Depends on User Story 2. Stops and the link share the retire path
- **Polish (Phase 6)**: Depends on User Stories 1–3. The exit fixture contains all three

### User Story Dependencies

- **User Story 1 (P1)**: Straight-line integer execution, HI and LO, load-use
- **User Story 2 (P1)**: Delay slots on that interpreter
- **User Story 3 (P2)**: Stops and the link. Independently testable with a one-word program once the retire path exists

### Within Each User Story

- Tests are written so they fail before the implementation task
- The exit fixture is last because it needs branches, the link, and ordinary arithmetic together

### Parallel Opportunities

- None. `src/cpu.zig` is one interpreter, so the tasks share a file

---

## Parallel Example: User Story 1

```bash
# Sequential: the tests and the interpreter are the same file.
Task: "Add the straight-line integer tests in src/cpu.zig"
Task: "Retire the non-branch encodings in src/cpu.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2
2. Complete Phase 3
3. Stop when a load is visible to the next instruction and division by zero does not stop

### Incremental Delivery

1. Fetch, budget, and stop
2. Straight-line integer instructions
3. Delay slots
4. Link and the remaining stops
5. The exit fixture, with wave 001 and 002 still passing

---

## Notes

- The fixture bytes and the assembly they correspond to live in the test. No assembler and no cartridge dump
- Kernel 64-bit integer mode until wave 004. The fixture builds kseg0 addresses with `ORI` and `DSLL` so they stay inside the wave 002 window
- Do not retire a reserved encoding as a nearby opcode
