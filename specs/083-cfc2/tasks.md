---
description: "Tasks for Vector flags"
---

# Tasks: Vector flags

**Input**: Design documents from `/specs/083-cfc2/`

**Tests**: `zig build test`, in `src/vu.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/vu.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Vector flags (Priority: P1)

- [X] T003 [US1] Packed control flags read 0x201. The unpacked half sets the first low and high compare bits. (`specs/083-cfc2/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/vu.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/vu.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
