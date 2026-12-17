---
description: "Tasks for a link store that fails across an interrupt and then retries"
---

# Tasks: Link retry

**Input**: Design documents from `/specs/032-link-retry/`

**Tests**: `zig build test`, in `src/cpu.zig`.

## Phase 1: Setup

- [X] T001 Use the timer handler from the exception tests in `src/cpu.zig`

## Phase 2: Foundational

- [X] T002 Clear the link record when an exception is taken in `src/cpu.zig`

## Phase 3: User Story 1 - Fail the store, then retry (Priority: P1)

- [X] T003 [US1] Pin the failed store of 7 and the retry of `0x11` (`specs/032-link-retry/spec.md`)
- [X] T004 [US1] Leave the failed store writing 0 and no memory (`src/cpu.zig`) (depends on T002, T003)

## Phase 4: Polish

- [X] T005 The wave 004 timer fixture still matches. `zig build test` passes

## Dependencies

The record is cleared before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/cpu.zig` is on the critical path.

## Implementation strategy

The failed store is the MVP. The retry follows it.
