---
description: "Tasks for the cartridge image"
---

# Tasks: Cartridge image

**Input**: Design documents from `/specs/001-cartridge/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/header.md, quickstart.md, `.specify/memory/constitution.md`

**Tests**: Required. `plan.md` sets the gate to `zig build test`. The constitution (Principle V) requires the fixture pin. Tests are `test` blocks in `src/cart.zig` and `src/cli.zig`. There is no `tests/` tree.

**Organization**: Tasks are grouped by user story. This wave is the header only. The bus, the CPU, and boot are later waves.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US3`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

Repository root, from `plan.md`:

```text
build.zig
build.zig.zon
src/root.zig
src/cart.zig
src/cli.zig
```

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Zig 0.16.0 package `ultra64` with no dependencies

- [X] T001 Create `build.zig.zon` at the repository root with package name `ultra64`, version `0.0.0`, minimum Zig `0.16.0`, and an empty dependency set (`specs/001-cartridge/plan.md` Technical Context)
- [X] T002 Create `build.zig` at the repository root that exposes the module `ultra64` from `src/root.zig`, installs the executable `ultra64` from `src/cli.zig`, and registers `zig build test` over the module and the command (`specs/001-cartridge/plan.md` Project Structure)
- [X] T003 Create compilable sources `src/root.zig`, `src/cart.zig`, and `src/cli.zig`. `src/root.zig` documents that the module does not open a path (`specs/001-cartridge/plan.md` Source Code)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The image types and the command dispatch. No story prints a header until this phase is complete.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T004 Define `Order`, `Header`, `Image`, and `RestoreError` in `src/cart.zig` for `data-model.md` `Cartridge image.order`, `data-model.md` `Cartridge image.bytes`, and `data-model.md` `Cartridge image.limit`. `default_limit` is 64 MiB. No restore behavior yet
- [X] T005 Dispatch `header`, `--help`, and `--version` in `src/cli.zig`. `--version` prints `ultra64 0.0.0`. Any other command exits 1 with one `ultra64:` line on standard error (`specs/001-cartridge/contracts/header.md` Errors). Do not restore an image in this task

**Checkpoint**: The package builds. `--version` prints `ultra64 0.0.0`. An unknown command exits 1.

---

## Phase 3: User Story 1 - Read a cartridge header (Priority: P1) 🎯 MVP

**Goal**: Three layouts of the fixture yield one header, and `ultra64 header` prints the pinned lines.

**Independent Test**: Restore the three layouts from `specs/001-cartridge/contracts/header.md` and compare every field. Run `ultra64 header` on the big-endian bytes (`specs/001-cartridge/spec.md` User Story 1).

### Tests for User Story 1

- [X] T006 [US1] Add failing `test` blocks in `src/cart.zig` that build the 64-byte fixture from `specs/001-cartridge/contracts/header.md`, restore `big`, `pair`, and `word`, and compare `data-model.md` `Header` fields Bus bytes, Clock word, Entry word, SDK word, Check bytes, Title bytes, Game code, and Version. Compare `formatReport` to the contract text, including `data-model.md` `Cartridge image.order` and the restored length
- [X] T007 [US1] Add a failing `test` block in `src/cli.zig` that writes the big-endian fixture to a temporary file, runs `ultra64 header`, and compares stdout to the contract text (`specs/001-cartridge/quickstart.md`)

### Implementation for User Story 1

- [X] T008 [US1] Implement `restore` and `formatReport` in `src/cart.zig` so T006 passes. Copy `data-model.md` `Cartridge image.bytes` into a buffer the caller frees. Detect the three first words from `specs/001-cartridge/research.md` Decision: Three layouts. Fill `data-model.md` `Header` from the offsets in `data-model.md` `Header` (depends on T004, T006)
- [X] T009 [US1] Implement `ultra64 header FILE` in `src/cli.zig` so T007 passes. The command reads the path. `restore` does not. Pass `data-model.md` `Cartridge image.limit` as `default_limit`. Print `formatReport` and exit 0 (depends on T005, T007, T008)

**Checkpoint**: The three layouts match, and `ultra64 header` matches the pinned text.

---

## Phase 4: User Story 3 - Reject an image that cannot hold a header (Priority: P1)

**Goal**: A short image, a mis-sized swapped image, and an image over the limit produce an error and no header.

**Independent Test**: Pass 63 bytes, an odd pair-swapped image, a word-swapped image whose length is not a multiple of four, and a 64-byte image with a limit of 32 (`specs/001-cartridge/spec.md` User Story 3, FR-007).

### Tests for User Story 3

- [X] T010 [US3] Add failing `test` blocks in `src/cart.zig` for a 63-byte image, a 65-byte pair-swapped image, a 66-byte word-swapped image, and `data-model.md` `Cartridge image.limit` set to 32 (`specs/001-cartridge/spec.md` User Story 3). Each call returns an error and no title

### Implementation for User Story 3

- [X] T011 [US3] Reject those inputs in `restore` so T010 passes. Pair order requires an even length. Word order requires a multiple of four. Length above `data-model.md` `Cartridge image.limit` is `TooLarge`. Length under 64 is `TooShort`. A rejected call does not return a header (depends on T008, T010)

**Checkpoint**: The User Story 1 fixture still matches. The four rejections return no title.

---

## Phase 5: User Story 2 - Accept a homebrew image (Priority: P2)

**Goal**: A first word other than the three known orders is read as big-endian.

**Independent Test**: A 64-byte image whose first byte is `0x81` yields a 20-byte title (`specs/001-cartridge/spec.md` User Story 2).

### Tests for User Story 2

- [X] T012 [P] [US2] Add a failing `test` block in `src/cart.zig` whose first byte is `0x81` and whose title is 20 bytes (`specs/001-cartridge/spec.md` User Story 2, SC-004). `data-model.md` `Cartridge image.order` is `big`
- [X] T013 [P] [US2] Add a failing `test` block in `src/cart.zig` whose title contains byte `0x01`, and expect `formatReport` to print `\x01` (`specs/001-cartridge/contracts/header.md` title escaping)

### Implementation for User Story 2

- [X] T014 [US2] Keep any first word other than the three known orders as big-endian in `src/cart.zig`, and escape title and game-code bytes outside `0x20`–`0x7E` as `\x` plus two uppercase hex digits, so T012 and T013 pass (depends on T008, T012, T013)

**Checkpoint**: The `0x81` image yields a title. The three known layouts still match.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: The quickstart gate

- [X] T015 Run `zig build test` and `zig build` from `specs/001-cartridge/quickstart.md`. `ultra64 --version` prints `ultra64 0.0.0`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies
- **Foundational (Phase 2)**: Depends on Setup. Blocks all user stories
- **User Story 1 (Phase 3)**: Depends on Foundational. Blocks User Stories 2 and 3, because they extend `restore`
- **User Story 3 (Phase 4)**: Depends on User Story 1
- **User Story 2 (Phase 5)**: Depends on User Story 1. Independent of User Story 3
- **Polish (Phase 6)**: Depends on the stories above

### User Story Dependencies

- **User Story 1 (P1)**: First story. The three layouts and the command
- **User Story 3 (P1)**: Rejection paths on the same `restore`
- **User Story 2 (P2)**: The default big-endian path and escaping

### Parallel Opportunities

- T012 and T013 touch different tests and can be written together
- Setup files T001 and T002 are sequential because `build.zig` names the package in `build.zig.zon`

---

## Parallel Example: User Story 2

```bash
Task: "Add the 0x81 homebrew test in src/cart.zig"
Task: "Add the title-escape test in src/cart.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2
2. Complete Phase 3
3. Stop and run the three-layout test and `ultra64 header`

### Incremental Delivery

1. Setup and dispatch
2. User Story 1 prints the fixture
3. User Story 3 rejects a bad length
4. User Story 2 accepts an unknown first word

---

## Notes

- Tests live in `src/cart.zig` and `src/cli.zig`
- The library does not open a path
- Do not add a bus, a CPU, or a boot sequence in this wave
