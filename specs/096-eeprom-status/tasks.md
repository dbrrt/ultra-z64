---
description: "Tasks for EEPROM status"
---

# Tasks: EEPROM status

**Input**: Design documents from `/specs/096-eeprom-status/`

**Tests**: `zig build test`, in `src/si.zig`.

## Phase 1: Setup

- [X] T001 Pin the behavior in `src/si.zig`

## Phase 2: Foundational

- [X] T002 Keep an earlier pin matching (`specs/ROADMAP.md`)

## Phase 3: User Story 1 - EEPROM status (Priority: P1)

- [X] T003 [US1] A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF. (`specs/096-eeprom-status/contracts/pin.md`)
- [X] T004 [US1] Land the pin in `src/si.zig` (depends on T001, T003)

## Phase 4: Polish

- [X] T005 `zig build test` passes

## Dependencies

The pin is checked before the earlier fixture is re-run. No parallel tasks.

## Parallel example

None. `src/si.zig` is on the critical path.

## Implementation strategy

The pinned result is the MVP.
