---
description: "Tasks for the latched video interrupt"
---

# Tasks: Video latch

**Input**: Design documents from `/specs/031-vi-latch/`

**Tests**: `zig build test`, in `src/machine.zig`.

## Phase 1: Setup

- [X] T001 Leave the video bit set when the line moves on in `src/vi.zig`

## Phase 2: Foundational

- [X] T002 Clear that bit from a write of the current-line register without storing the value in `src/vi.zig`

## Phase 3: User Story 1 - Hold the interrupt (Priority: P1)

- [X] T003 [US1] Pin line 2, line 3, and a clearing write that leaves the line at 3 (`specs/031-vi-latch/contracts/latch.md`)
- [X] T004 [US1] Publish the match without clearing a later line in `src/vi.zig` (depends on T001, T002, T003)

## Phase 4: Polish

- [X] T005 The wave 010 rectangle still matches. `zig build test` passes

## Dependencies

The latch exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/vi.zig` is on the critical path.

## Implementation strategy

The bit that survives line 3 is the MVP. The clearing write follows it.
