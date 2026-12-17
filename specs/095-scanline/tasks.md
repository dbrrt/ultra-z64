---
description: "Tasks for Scanline"
---

# Tasks: Scanline

**Input**: Design documents from `/specs/095-scanline/`

**Tests**: `zig build test`, in `src/vi.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/vi.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Scanline (Priority: P1)

- [X] T003 [US1] A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down. (`specs/095-scanline/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/vi.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/vi.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
