---
description: "Tasks for Live window"
---

# Tasks: Live window

**Input**: Design documents from `/specs/097-live-window/`

**Tests**: `zig build test`, in `src/run.zig` and `src/window.zig`. The tests do not open a window.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/run.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Live window (Priority: P1)

- [X] T003 [US1] Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run. (`specs/097-live-window/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/run.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/run.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
