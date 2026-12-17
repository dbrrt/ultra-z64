---
description: "Tasks for RSP likely branches"
---

# Tasks: RSP likely branch

**Input**: Design documents from `/specs/026-rsp-likely/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Name the nullify bit on the delay slot in `src/rsp.zig` (`data-model.md` Likely branch.nullify)

## Phase 2: Foundational

- [X] T002 Skip a nullified slot in `src/rsp.zig` (`data-model.md` Likely branch.untaken)

## Phase 3: User Story 1 - Skip an untaken slot (Priority: P1)

- [X] T003 [US1] Pin the taken slot of 7 and the skipped branch (`specs/026-rsp-likely/contracts/likely.md`)
- [X] T004 [US1] Retire BEQL, BNEL, BLEZL, BGTZL, BLTZL, and BGEZL (`data-model.md` Likely branch.taken, Likely branch.untaken) (depends on T001, T002, T003)

## Phase 4: User Story 2 - The link is written either way (Priority: P1)

- [X] T005 [US2] Pin an untaken BLTZALL whose link is 8 (`specs/026-rsp-likely/contracts/likely.md`)
- [X] T006 [US2] Write the link for BLTZALL and BGEZALL before the slot is skipped (`data-model.md` Link.forms, Link.value) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The wave 011 delay slot still writes 7. `zig build test` passes

## Dependencies

The nullify bit exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The untaken BEQL is the MVP. The link forms follow it. The wave 011 pin stays.
