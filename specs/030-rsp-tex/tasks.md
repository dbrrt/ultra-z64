---
description: "Tasks for the RSP texture rectangle frame"
---

# Tasks: RSP texture rectangle

**Input**: Design documents from `/specs/030-rsp-tex/`

**Tests**: `zig build test`, in `src/run.zig`.

## Phase 1: Setup

- [X] T001 Name the fixture image in `src/run.zig` (`data-model.md` Program.list, Frame.row)

## Phase 2: Foundational

- [X] T002 Place the four texels past the program in `src/run.zig` (`data-model.md` Frame.row)

## Phase 3: User Story 1 - Present the four texels (Priority: P1)

- [X] T003 [US1] Pin 1215 instructions and the row red, green, blue, white, clear (`specs/030-rsp-tex/contracts/frame.md`)
- [X] T004 [US1] Multiply, take the likely branch, and write the mode word with a partial store (`data-model.md` Program.multiply, Program.branch, Program.partial) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Keep the earlier pins (Priority: P1)

- [X] T005 [US2] Keep the wave 024 image at 1127 red pixels (`specs/030-rsp-tex/contracts/frame.md`)
- [X] T006 [US2] Build only commands the rectangle wave already paints (`data-model.md` Program.list, Frame.rest) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 A second run matches. `zig build test` passes

## Dependencies

The image exists before the count is pinned. No parallel tasks.

## Parallel example

None. `src/run.zig` is on the critical path.

## Implementation strategy

The row is the MVP. The retired count is pinned from that image. The wave 024 pin stays at 1127.
