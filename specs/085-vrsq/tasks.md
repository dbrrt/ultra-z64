---
description: "Tasks for Vector root"
---

# Tasks: Vector root

**Input**: Design documents from `/specs/085-vrsq/`

**Tests**: `zig build test`, in `src/vu.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/vu.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Vector root (Priority: P1)

- [X] T003 [US1] Reciprocal square root of one is lane 0x7FF0. (`specs/085-vrsq/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/vu.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/vu.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
