---
description: "Tasks for pipe sync and full sync"
---

# Tasks: DP sync

**Input**: Design documents from `/specs/019-dp-sync/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Name pipe sync and full sync on the command trace in `src/rdp.zig` (`data-model.md` Sync.pipe, Sync.full)

## Phase 2: Foundational

- [X] T002 Clear busy on both syncs before the end write returns, and set the DP interrupt only for full sync (`data-model.md` Sync.busy, Sync.interrupt)

## Phase 3: User Story 1 - Finish the sync before the write returns (Priority: P1)

- [X] T003 [US1] Pin busy after a fill-color command, a pipe sync, and a full sync (`specs/019-dp-sync/contracts/sync.md`)
- [X] T004 [US1] Update busy from the last command in `src/rdp.zig` (`data-model.md` Sync.busy, Sync.interrupt) (depends on T002, T003)

## Phase 4: User Story 2 - Keep the fill picture (Priority: P1)

- [X] T005 [US2] The 8 by 8 fill is still 64 red pixels, and Count is unchanged (`specs/019-dp-sync/spec.md` User Story 2)

## Phase 5: Polish

- [X] T006 `zig build test` passes, including the wave 014 fill and physical `0x04900000`

## Dependencies

The opcodes exist before the pin. No parallel tasks.

## Parallel example

None.

## Implementation strategy

Pipe sync clearing busy is the new pin. Full sync already raised the
interrupt. The fill stays green.
