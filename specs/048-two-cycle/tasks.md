---
description: "Tasks for Two-cycle blend"
---

# Tasks: Two-cycle blend

**Input**: Design documents from `/specs/048-two-cycle/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Two-cycle blend (Priority: P1)

- [X] T003 [US1] Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop. (`specs/048-two-cycle/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The half blend is the MVP.
