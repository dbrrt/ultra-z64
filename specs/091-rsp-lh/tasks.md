---
description: "Tasks for RSP half load"
---

# Tasks: RSP half load

**Input**: Design documents from `/specs/091-rsp-lh/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rsp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - RSP half load (Priority: P1)

- [X] T003 [US1] A signed half load of 0xFF80 reads 0xFFFFFF80. (`specs/091-rsp-lh/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rsp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
