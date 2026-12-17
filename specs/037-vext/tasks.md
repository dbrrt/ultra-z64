---
description: "Tasks for Vector pack"
---

# Tasks: Vector pack

**Input**: Design documents from `/specs/037-vext/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rsp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Vector pack (Priority: P1)

- [X] T003 [US1] VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane. (`specs/037-vext/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rsp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The eight lanes are the MVP.
