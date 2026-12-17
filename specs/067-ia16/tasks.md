---
description: "Tasks for Intensity alpha 16"
---

# Tasks: Intensity alpha 16

**Input**: Design documents from `/specs/067-ia16/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Intensity alpha 16 (Priority: P1)

- [X] T003 [US1] A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches. (`specs/067-ia16/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
