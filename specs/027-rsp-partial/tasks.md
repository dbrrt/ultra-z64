---
description: "Tasks for RSP partial word loads and stores"
---

# Tasks: RSP partial word

**Input**: Design documents from `/specs/027-rsp-partial/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Name the aligned word inside data memory in `src/rsp.zig` (`data-model.md` Partial load.address, Partial load.aligned)

## Phase 2: Foundational

- [X] T002 Merge a 32-bit word the way the integer core does in `src/rsp.zig` (`data-model.md` Partial load.merge, Partial store.covered)

## Phase 3: User Story 1 - Assemble a word (Priority: P1)

- [X] T003 [US1] Pin `0x11223344` and a second run (`specs/027-rsp-partial/contracts/partial.md`)
- [X] T004 [US1] Retire LWL and LWR (`data-model.md` Partial load.merge) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Leave the other bytes (Priority: P1)

- [X] T005 [US2] Pin the bytes `01 AA BB CC` and the untouched byte `0x55` (`specs/027-rsp-partial/contracts/partial.md`)
- [X] T006 [US2] Retire SWL and SWR (`data-model.md` Partial store.uncovered) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The wave 011 misaligned load still reads `0x22334455`. `zig build test` passes

## Dependencies

The merge exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The assembled word is the MVP. The partial store follows it. The wave 011 load stays.
