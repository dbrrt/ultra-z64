---
description: "Tasks for Line read"
---

# Tasks: Line read

**Input**: Design documents from `/specs/035-line-read/`

**Tests**: `zig build test`, in `src/machine.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/machine.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Line read (Priority: P1)

- [X] T003 [US1] The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3. (`specs/035-line-read/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/machine.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/machine.zig` is on the critical path.

## Implementation strategy

The read at line 3 is the MVP.
