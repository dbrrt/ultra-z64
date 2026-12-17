---
description: "Tasks for Cause read"
---

# Tasks: Cause read

**Input**: Design documents from `/specs/034-cause-read/`

**Tests**: `zig build test`, in `src/cpu.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/cpu.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Cause read (Priority: P1)

- [X] T003 [US1] A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2. (`specs/034-cause-read/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/cpu.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/cpu.zig` is on the critical path.

## Implementation strategy

The read of Cause is the MVP.
