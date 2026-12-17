---
description: "Tasks for Depth triangle"
---

# Tasks: Depth triangle

**Input**: Design documents from `/specs/098-depth-tri/`

**Tests**: `zig build test`, in `src/rdp.zig` and `src/cli.zig`. The tests do not open a window.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Depth triangle (Priority: P1)

- [X] T003 [US1] A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks. (`specs/098-depth-tri/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
