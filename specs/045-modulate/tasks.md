---
description: "Tasks for Modulate"
---

# Tasks: Modulate

**Input**: Design documents from `/specs/045-modulate/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Modulate (Priority: P1)

- [X] T003 [US1] Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0. (`specs/045-modulate/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The shifted red channel is the MVP.
