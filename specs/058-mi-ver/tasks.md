---
description: "Tasks for MI version"
---

# Tasks: MI version

**Input**: Design documents from `/specs/058-mi-ver/`

**Tests**: `zig build test`, in `src/mi.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/mi.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - MI version (Priority: P1)

- [X] T003 [US1] The version word reads 0x02020102. A write leaves that read and leaves pending clear. (`specs/058-mi-ver/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/mi.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/mi.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
