---
description: "Tasks for Triangle depth"
---

# Tasks: Triangle depth

**Input**: Design documents from `/specs/047-z-tri/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Triangle depth (Priority: P1)

- [X] T003 [US1] The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green. (`specs/047-z-tri/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The farther rectangle is the MVP.
