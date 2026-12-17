---
description: "Tasks for reading the latched video bit from the pending register"
---

# Tasks: Pending read

**Input**: Design documents from `/specs/033-pending-read/`

**Tests**: `zig build test`, in `src/machine.zig`.

## Phase 1: Setup

- [X] T001 Keep the video bit when the line moves in `src/vi.zig`

## Phase 2: Foundational

- [X] T002 Return that bit from a read of the pending register in `src/mi.zig`

## Phase 3: User Story 1 - Read the bit after the line moves (Priority: P1)

- [X] T003 [US1] Pin the read at line 3 and the clearing write (`specs/033-pending-read/spec.md`)
- [X] T004 [US1] Leave the read returning bit 3 until the line register is written (`src/machine.zig`) (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The latch exists before the read is pinned. No parallel tasks.

## Parallel example

None.

## Implementation strategy

The read at line 3 is the MVP. The clearing write is the same one wave 031 pinned.
