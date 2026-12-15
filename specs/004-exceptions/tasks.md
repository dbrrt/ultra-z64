---
description: "Tasks for coprocessor 0 and exceptions"
---

# Tasks: Exceptions

**Input**: Design documents from `/specs/004-exceptions/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/cop0.md, quickstart.md, `.specify/memory/constitution.md`

**Tests**: Required. `plan.md` sets the gate to `zig build test`. Tests are `test` blocks in `src/cpu.zig`. There is no `tests/` tree. Wave 001 through 003 tests stay where they are.

**Organization**: Tasks are grouped by user story. This wave adds coprocessor 0 and turns the wave 003 stops, except a branch in a delay slot and an unknown physical address, into exceptions. No new command.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US3`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

Repository root, from `plan.md`:

```text
src/cop0.zig
src/cpu.zig
src/root.zig
```

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Coprocessor 0 is part of the `ultra64` module

- [X] T001 Create `src/cop0.zig`, reference it from `src/root.zig`, and add a coprocessor 0 field on `Cpu` in `src/cpu.zig`, so `zig build test` still runs the wave 001 through 003 tests (`specs/004-exceptions/plan.md` Source Code)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The registers exist and can be moved. No exception is taken until this exists.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T002 Add failing `test` blocks in `src/cpu.zig` that a reset coprocessor 0 has Status `0x00400004` and Config `0x7006E463`, that PRId reads `0x00000B22` and ignores a write, that a Status bit the manual reads as zero does not stick, that WatchLo keeps a written value, and that a Compare write clears the timer bit (`specs/004-exceptions/contracts/cop0.md` Registers, `data-model.md` `Coprocessor 0.PRId`)
- [X] T003 Implement register storage, reset, and coprocessor 0 moves in `src/cop0.zig` and `src/cpu.zig` so T002 passes. `data-model.md` `Coprocessor 0.PRId` is constant and ignores writes. Status reset `0x00400004` and Config reset `0x7006E463` apply only when a test asks for a reset machine. A write stores the value, and a Status bit that reads as zero is stored as zero. Register numbers absent from `contracts/cop0.md` are rejected. MFC0 sign-extends the low 32 bits; DMFC0 and DMTC0 move the full 64 (`specs/004-exceptions/contracts/cop0.md` Registers) (depends on T001, T002)

**Checkpoint**: PRId reads `0x00000B22`. A reset machine shows the contract's Status and Config.

---

## Phase 3: User Story 1 - Enter and leave a handler (Priority: P1) 🎯 MVP

**Goal**: A system call enters the general vector and ERET returns. A delay-slot fault restarts at the branch.

**Independent Test**: A system call at a known address, a handler that returns, and a delay-slot address error (`specs/004-exceptions/spec.md` User Story 1).

### Tests for User Story 1

- [X] T004 [US1] Add failing `test` blocks in `src/cpu.zig` for a system call whose handler is ERET, a system call in a delay slot, an unaligned load in a delay slot, the boot vector, BREAK, a reserved encoding, coprocessor 1 disabled, coprocessor 2, a firing trap, an unaligned store that writes nothing, ERET through ErrorEPC, and a second exception that stops (`specs/004-exceptions/spec.md` User Story 1, `specs/004-exceptions/contracts/cop0.md` Vectors, ExcCode, Return, What still stops)

### Implementation for User Story 1

- [X] T005 [US1] Take exceptions from `src/cpu.zig` through `src/cop0.zig` so T004 passes. Write `data-model.md` `Exception frame.code`, `Exception frame.restart`, `Exception frame.delay`, and `Exception frame.vector`. For a system call that is not in a delay slot, `spec.md` User Story 1 narrows restart to the next instruction; a fault in the slot still restarts at the branch and sets the branch-delay bit. The general vector is `0x80000180`, or `0xBFC00380` when Status bit 22 is set. ERET resumes at EPC, or at ErrorEPC when the error level is set, clears that level, and clears the branch-delay bit. An exception while either level is set stops. Alignment faults become address errors, write BadVAddr, and do not write the destination or memory. An unknown physical address and a branch in a delay slot still stop. Coprocessor 1 enable is Status bit 29 so post-boot `0x34000000` enables it; bit 28 is coprocessor 0 and is ignored in kernel mode (`specs/007-boot/contracts/boot.md`) (depends on T003, T004)

**Checkpoint**: A system call returns to the next instruction. A delay-slot address error saves the branch.

---

## Phase 4: User Story 2 - Keep the destination on overflow (Priority: P1)

**Goal**: Signed overflow enters the handler and leaves the destination unchanged.

**Independent Test**: `ADD` of two large positive values with the overflow code recorded (`specs/004-exceptions/spec.md` User Story 2).

### Tests for User Story 2

- [X] T006 [US2] Change the signed-overflow assertions in `src/cpu.zig` so `ADD`, `ADDI`, `SUB`, `DADD`, `DADDI`, and `DSUB` leave the destination unchanged and report overflow (`specs/004-exceptions/spec.md` User Story 2, `specs/004-exceptions/contracts/cop0.md` ExcCode)

### Implementation for User Story 2

- [X] T007 [US2] Raise overflow from the trapping add and subtract path in `src/cpu.zig` so T006 passes, without writing the destination (depends on T005, T006)

**Checkpoint**: An overflowing add keeps its old destination. The unsigned forms still wrap.

---

## Phase 5: User Story 3 - Take one timer interrupt (Priority: P2)

**Goal**: Count advances once per retired instruction. One timer interrupt is taken when the mask and the master enable allow it.

**Independent Test**: Set Compare a few instructions ahead, enable the timer, and count handler entries (`specs/004-exceptions/spec.md` User Story 3).

### Tests for User Story 3

- [X] T008 [US3] Add failing `test` blocks in `src/cpu.zig` that a run whose Count reaches Compare with the timer enabled enters the handler once with the interrupt code and the timer bit set, that the same run with the master enable clear sets the timer bit and does not enter the handler, and that a nullified likely slot does not advance Count (`specs/004-exceptions/spec.md` User Story 3, `data-model.md` `Count`)

### Implementation for User Story 3

- [X] T009 [US3] Advance `data-model.md` `Count` by one after each retired instruction in `src/cop0.zig`, including an executed delay slot and excluding a nullified likely slot. Set Cause bit 15 when Count's low 32 bits equal Compare. Take the interrupt at the next instruction boundary only when Status bit 0 and Status bit 15 are set and both exception levels are clear, so T008 passes (`specs/004-exceptions/contracts/cop0.md` Timer) (depends on T007, T008)

**Checkpoint**: One timer interrupt is taken. With the master enable clear, the bit sets and execution continues.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: The wave 003 pin and the earlier waves

- [X] T010 Confirm the wave 003 exit fixture in `src/cpu.zig` still matches its registers, HI, LO, and the word at physical `0x1000` (`specs/004-exceptions/spec.md` FR-007, `specs/003-integer-cpu/quickstart.md`)
- [X] T011 Run `zig build test` from `specs/004-exceptions/quickstart.md` and confirm the wave 001 through 003 tests still pass

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies
- **Foundational (Phase 2)**: Depends on Setup. Blocks every story
- **User Story 1 (Phase 3)**: Depends on Foundational. The handler path is the MVP
- **User Story 2 (Phase 4)**: Depends on User Story 1. Overflow uses the same entry path
- **User Story 3 (Phase 5)**: Depends on User Story 2. The interrupt is taken on that entry path
- **Polish (Phase 6)**: Depends on User Stories 1–3

### User Story Dependencies

- **User Story 1 (P1)**: Exception entry, ERET, and the vectors. No dependency on overflow or the timer
- **User Story 2 (P1)**: Overflow instead of the wave 003 stop. Independently testable once entry exists
- **User Story 3 (P2)**: Count and one timer interrupt. Independently testable once entry exists

### Within Each User Story

- Tests are written so they fail before the implementation task
- The wave 003 fixture is last because it must survive every story

### Parallel Opportunities

- None. `src/cpu.zig` and `src/cop0.zig` are one interpreter, and each task depends on the previous one

---

## Parallel Example: User Story 1

```bash
# Sequential: the tests and the interpreter share src/cpu.zig.
Task: "Add the syscall, ERET, and delay-slot tests in src/cpu.zig"
Task: "Take exceptions from src/cpu.zig through src/cop0.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2
2. Complete Phase 3
3. Stop when a system call returns to the next instruction

### Incremental Delivery

1. Registers, PRId, and moves
2. System call, ERET, and the delay-slot address error
3. Overflow keeps the destination
4. One timer interrupt
5. The wave 003 fixture, with earlier tests still passing

---

## Notes

- A default machine stays zeroed. Reset values apply when a test calls reset
- Coprocessor 1 enable is Status bit 29. Bit 28 is coprocessor 0, ignored while the machine is kernel
- Do not raise reset, bus error, cache error, or watchpoint. A branch in a delay slot still stops
- The wave 003 fixture has no overflow, system call, or unaligned access that executes
