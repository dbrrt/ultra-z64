---
description: "Tasks for Load step"
---

# Tasks: Load step

**Input**: Design documents from `/specs/093-load-step/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Load step (Priority: P1)

- [X] T003 [US1] Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1. (`specs/093-load-step/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
