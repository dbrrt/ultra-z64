---
description: "Tasks for Four-bit intensity"
---

# Tasks: Four-bit intensity

**Input**: Design documents from `/specs/041-i4/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/rdp.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Four-bit intensity (Priority: P1)

- [X] T003 [US1] The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd. (`specs/041-i4/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/rdp.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The white and black pair is the MVP.
