---
description: "Tasks for Domain two"
---

# Tasks: Domain two

**Input**: Design documents from `/specs/053-pi-dom2/`

**Tests**: `zig build test`, in `src/pi.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/pi.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - Domain two (Priority: P1)

- [X] T003 [US1] Domain-2 words read 1, 2, 3, and 4. The next word and physical 0x04900000 stay unmapped. Release stays 0x12. (`specs/053-pi-dom2/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/pi.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/pi.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
