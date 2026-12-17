---
description: "Tasks for Fog color"
---

# Tasks: Fog color

**Input**: Design documents from `/specs/061-fog/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Fog color (Priority: P1)

- [X] T003 [US1] Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red. (`specs/061-fog/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
