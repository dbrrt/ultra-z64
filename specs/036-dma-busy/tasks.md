---
description: "Tasks for DMA busy"
---

# Tasks: DMA busy

**Input**: Design documents from `/specs/036-dma-busy/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rsp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - DMA busy (Priority: P1)

- [X] T003 [US1] A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted. (`specs/036-dma-busy/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rsp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The second copy is the MVP.
