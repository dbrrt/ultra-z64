---
description: "Tasks for the physical bus"
---

# Tasks: Physical bus

**Input**: Design documents from `/specs/002-bus/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/bus.md, quickstart.md, `.specify/memory/constitution.md`

**Tests**: Required. `plan.md` sets the gate to `zig build test`. Tests are `test` blocks in `src/machine.zig`. There is no `tests/` tree. Wave 001 tests stay in `src/cart.zig` and `src/cli.zig`.

**Organization**: Tasks are grouped by user story. This wave adds RDRAM and the cartridge window. No CPU and no new command.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US3`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

Repository root, from `plan.md`:

```text
src/bus.zig
src/machine.zig
src/root.zig
```

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The two new files compile as part of the `ultra64` module

- [X] T001 Create `src/bus.zig` and `src/machine.zig`, and reference both from `src/root.zig`, so `zig build test` still runs the wave 001 tests (`specs/002-bus/plan.md` Source Code)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: A machine with a legal RDRAM size. No story access runs until creation rejects a bad size.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T002 Add a failing `test` block in `src/machine.zig` that rejects a size other than `data-model.md` `Machine.size` (`specs/002-bus/spec.md` FR-001)
- [X] T003 Implement `Machine.init` and `Machine.deinit` in `src/machine.zig` so T002 passes. Accept only `0x400000` and `0x800000`. Zero `data-model.md` `Machine.rdram`. Borrow `data-model.md` `Machine.cart` from the caller and do not copy it (depends on T001, T002)

**Checkpoint**: A 4 MiB machine exists. A 1 MiB size fails before an access.

---

## Phase 3: User Story 1 - Store a word and read it back (Priority: P1) 🎯 MVP

**Goal**: Big-endian loads and stores in RDRAM, through kseg0, for 4 MiB and 8 MiB.

**Independent Test**: Store `0x01020304` at physical 0 and read the word and the bytes (`specs/002-bus/spec.md` User Story 1).

### Tests for User Story 1

- [X] T004 [US1] Add failing `test` blocks in `src/machine.zig` for a word `0x01020304`, a halfword `0xABCD`, a byte `0x7F`, and a doubleword `0x0102030405060708` at physical 0 (`specs/002-bus/contracts/bus.md` Endianness). Include an unaligned word that leaves the first byte unchanged, a kseg0 store visible at physical 0, and physical `0x400000` accepted on 8 MiB and rejected on 4 MiB (`data-model.md` `Machine.size`, `data-model.md` `Access.width`)

### Implementation for User Story 1

- [X] T005 [US1] Implement translate, load, and store in `src/bus.zig` and `src/machine.zig` so T004 passes. kseg0 and kseg1 clear the top three bits (`data-model.md` `Translation`). Widths are 1, 2, 4, and 8. An unaligned access writes nothing. A fault value carries the address (`specs/002-bus/contracts/bus.md` Alignment and Errors) (depends on T003, T004)

**Checkpoint**: The word `0x01020304` reads back as the bytes `01 02 03 04`.

---

## Phase 4: User Story 2 - See the cartridge through the bus (Priority: P1)

**Goal**: The restored image is readable at `0x10000000` and at `0xB0000000`. A store there fails.

**Independent Test**: Load the wave 001 fixture at both addresses (`specs/002-bus/spec.md` User Story 2).

### Tests for User Story 2

- [X] T006 [US2] Add a failing `test` block in `src/machine.zig` that loads a word at physical `0x10000000` and virtual `0xB0000000`, then stores a word into the window and loads it again (`specs/002-bus/contracts/bus.md` Window). The fixture is the 64-byte wave 001 image, built in the test

### Implementation for User Story 2

- [X] T007 [US2] Map `data-model.md` `Machine.cart` at physical `0x10000000` for `cart.len` bytes in `src/bus.zig`. Reads return the caller's bytes. Writes return a read-only fault and leave the bytes unchanged (depends on T005, T006)

**Checkpoint**: Both addresses return `0x80371240`. The store does not change that word.

---

## Phase 5: User Story 3 - Reject an address nothing maps (Priority: P1)

**Goal**: Physical `0x04900000` and a virtual address outside kseg0 and kseg1 fail, and a failed store writes nothing.

**Independent Test**: Load and store physical `0x04900000` (`specs/002-bus/spec.md` User Story 3).

### Tests for User Story 3

- [X] T008 [US3] Add failing `test` blocks in `src/machine.zig` for a load and a store at physical `0x04900000`, and for a load at virtual `0` (`specs/002-bus/spec.md` SC-004, FR-004). The fault names `0x04900000`. The byte at physical 0 stays `0` after the failed store

### Implementation for User Story 3

- [X] T009 [US3] Return an unmapped fault from `src/bus.zig` for every physical address outside RDRAM and outside the cartridge window, including `0x04900000`, and for every virtual address outside kseg0 and kseg1. Do not answer with zero (depends on T005, T008)

**Checkpoint**: The wave 001 tests still pass. `0x04900000` is still an error.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: The quickstart gate

- [X] T010 Run `zig build test` from `specs/002-bus/quickstart.md` and confirm the wave 001 tests still pass

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies
- **Foundational (Phase 2)**: Depends on Setup
- **User Story 1 (Phase 3)**: Depends on Foundational. Blocks the later stories because they use the same load and store
- **User Story 2 (Phase 4)**: Depends on User Story 1
- **User Story 3 (Phase 5)**: Depends on User Story 1. The unmapped path is the same function as the RDRAM miss
- **Polish (Phase 6)**: Depends on the stories above

### User Story Dependencies

- **User Story 1 (P1)**: RDRAM endianness, alignment, kseg0, and the 8 MiB edge
- **User Story 2 (P1)**: The cartridge window on that bus
- **User Story 3 (P1)**: The permanent unknown address

### Parallel Opportunities

- T006 and T008 can be written as tests before their implementations, in either order, after T005

---

## Parallel Example: User Story 2 and User Story 3

```bash
Task: "Add the cartridge window test in src/machine.zig"
Task: "Add the 0x04900000 test in src/machine.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2
2. Complete Phase 3
3. Stop when `0x01020304` reads back as `01 02 03 04`

### Incremental Delivery

1. A sized, zeroed RDRAM
2. Big-endian access and kseg0
3. The cartridge window
4. The unknown-address pin

---

## Notes

- The library does not open a path
- Do not map RCP registers in this wave
- A later wave may map a device. It must not map `0x04900000`
