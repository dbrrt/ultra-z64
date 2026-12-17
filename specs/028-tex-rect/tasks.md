---
description: "Tasks for a one-cycle texture rectangle"
---

# Tasks: Texture rectangle

**Input**: Design documents from `/specs/028-tex-rect/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Name the one-cycle texture rectangle in `src/rdp.zig` (`data-model.md` Rectangle.opcode, Rectangle.mode)

## Phase 2: Foundational

- [X] T002 Sample at the copy step in `src/rdp.zig` (`data-model.md` Rectangle.step, Rectangle.texel)

## Phase 3: User Story 1 - Paint the four texels (Priority: P1)

- [X] T003 [US1] Pin red, green, blue, white, and a clear fifth pixel (`specs/028-tex-rect/contracts/rectangle.md`)
- [X] T004 [US1] Replace the pixel from opcodes `0x24` and `0x25` in one-cycle mode (`data-model.md` Rectangle.texel) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Refuse a different step (Priority: P1)

- [X] T005 [US2] Pin a step of `0x2000` that leaves the first pixel unchanged (`specs/028-tex-rect/contracts/rectangle.md`)
- [X] T006 [US2] Refuse any step other than `0x1000` by `0x0400` before a write (`data-model.md` Rectangle.step) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The copy rectangle still matches. `zig build test` passes

## Dependencies

The sampler exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The four texels are the MVP. The refused step follows. The copy pin stays.
