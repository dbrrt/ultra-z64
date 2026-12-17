---
description: "Tasks for Alpha compare"
---

# Tasks: Alpha compare

**Input**: Design documents from `/specs/046-alpha/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Alpha compare (Priority: P1)

- [X] T003 [US1] A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row. (`specs/046-alpha/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The skipped texel is the MVP.
