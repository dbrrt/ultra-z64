---
description: "Tasks for Four-bit index"
---

# Tasks: Four-bit index

**Input**: Design documents from `/specs/042-ci4/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Four-bit index (Priority: P1)

- [X] T003 [US1] Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops. (`specs/042-ci4/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The red and green pair is the MVP.
