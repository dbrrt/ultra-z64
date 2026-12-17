---
description: "Tasks for the main processor starting the scalar RSP program"
---

# Tasks: RSP task

**Input**: Design documents from `/specs/022-rsp-task/`

**Tests**: `zig build test`, in `src/cpu.zig`. The vector pin stays in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Keep the five scalar words and the data words on the RSP windows (`data-model.md` Task.left, Task.right, Task.code, Task.sum)

## Phase 2: Foundational

- [X] T002 Clear halt from a main-processor store and retire one RSP instruction per retired main instruction while halt is clear (`data-model.md` Break.start, Break.halted)

## Phase 3: User Story 1 - See the sum and the break (Priority: P1)

- [X] T003 [US1] Pin the stored 5, the RSP interrupt, and a second run (`specs/022-rsp-task/contracts/task.md`)
- [X] T004 [US1] Have the main processor write the program, store status `0x101`, and poll until break in `src/cpu.zig` (`data-model.md` Break.start, Break.broke, Break.interrupt, Task.sum) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Keep the vector sum (Priority: P1)

- [X] T005 [US2] Leave the display-processor trace empty (`data-model.md` Display)
- [X] T006 [US2] The vector-wave sum still matches (`specs/012-rsp-vector/contracts/vector.md`) (depends on T004)

## Phase 5: Polish

- [X] T007 `zig build test` passes, including the wave 003 pin and physical `0x04900000`

## Dependencies

The windows exist before the CPU program. The vector pin is last. No
parallel tasks.

## Parallel example

None. `src/cpu.zig` is on the critical path.

## Implementation strategy

The stored 5 is the MVP. The interrupt and the empty display trace
follow it. The vector sum stays green.
