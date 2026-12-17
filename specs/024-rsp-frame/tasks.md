---
description: "Tasks for an RSP program that paints the red fill rectangle"
---

# Tasks: RSP frame

**Input**: Design documents from `/specs/024-rsp-frame/`

**Tests**: `zig build test`, in `src/run.zig`. The wave 003 pin stays in `src/cpu.zig`.

## Phase 1: Setup

- [X] T001 Build the 28-word RSP program that stores the five fill commands (`data-model.md` Program.words, List.commands, List.source)

## Phase 2: Foundational

- [X] T002 Have the main processor copy that program, clear halt, and program the 8 by 8 frame in `src/run.zig` (`data-model.md` Program.copy, Program.start, Frame.video)

## Phase 3: User Story 1 - Present the red rectangle (Priority: P1)

- [X] T003 [US1] Pin 1127 retired instructions, 64 red pixels, and a second run (`specs/024-rsp-frame/contracts/frame.md`)
- [X] T004 [US1] Launch the fixture for one blank from `src/run.zig` (`data-model.md` Frame.blank, Frame.retired, Frame.pixels) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Keep the earlier pins (Priority: P1)

- [X] T005 [US2] Use no triangle opcode in the list (`data-model.md` List.commands)
- [X] T006 [US2] The wave 003 pin still matches (`specs/003-integer-cpu/contracts/integer.md`) (depends on T004)

## Phase 5: Polish

- [X] T007 `zig build test` passes, including physical `0x04900000`

## Dependencies

The RSP program exists before the CPU copies it. The present is last.
No parallel tasks.

## Parallel example

None. `src/run.zig` is on the critical path.

## Implementation strategy

The red rectangle is the MVP. The retired count and the second run
follow it. The wave 003 pin stays green.
