---
description: "Tasks for Load intensity"
---

# Tasks: Load intensity

**Input**: Design documents from `/specs/049-load-i8/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Load intensity (Priority: P1)

- [X] T003 [US1] Four bytes land at the start of texture memory. A load that does not fit writes none of them. (`specs/049-load-i8/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The four bytes are the MVP.
