---
description: "Tasks for Eight-bit intensity"
---

# Tasks: Eight-bit intensity

**Input**: Design documents from `/specs/040-i8/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Eight-bit intensity (Priority: P1)

- [X] T003 [US1] Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image. (`specs/040-i8/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The three grays are the MVP.
