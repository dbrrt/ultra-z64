---
description: "Tasks for RSP pack"
---

# Tasks: RSP pack

**Input**: Design documents from `/specs/051-rsp-pack/`

**Tests**: `zig build test`, in `src/run.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/run.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - RSP pack (Priority: P1)

- [X] T003 [US1] After 1219 retired instructions and one blank, the row matches the wave 028 texels. A second run matches. The wave 030 count stays 1215. (`specs/051-rsp-pack/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/run.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/run.zig` is on the critical path.

## Implementation strategy

The row after 1219 instructions is the MVP.
