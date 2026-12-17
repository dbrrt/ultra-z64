---
description: "Tasks for RSP link"
---

# Tasks: RSP link

**Input**: Design documents from `/specs/090-jalr/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rsp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - RSP link (Priority: P1)

- [X] T003 [US1] The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped. (`specs/090-jalr/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rsp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
