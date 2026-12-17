---
description: "Tasks for Constant shade"
---

# Tasks: Constant shade

**Input**: Design documents from `/specs/038-shade/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Constant shade (Priority: P1)

- [X] T003 [US1] A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops. (`specs/038-shade/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The flat red pixels are the MVP.
