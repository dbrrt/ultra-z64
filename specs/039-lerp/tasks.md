---
description: "Tasks for Interpolated edge"
---

# Tasks: Interpolated edge

**Input**: Design documents from `/specs/039-lerp/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Interpolated edge (Priority: P1)

- [X] T003 [US1] Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green. (`specs/039-lerp/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The middle pixel is the MVP.
