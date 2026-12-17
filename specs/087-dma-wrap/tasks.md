---
description: "Tasks for DMA wrap"
---

# Tasks: DMA wrap

**Input**: Design documents from `/specs/087-dma-wrap/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rsp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - DMA wrap (Priority: P1)

- [X] T003 [US1] A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9. (`specs/087-dma-wrap/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rsp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
