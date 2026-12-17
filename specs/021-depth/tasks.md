---
description: "Tasks for a 16-bit depth compare of two rectangles"
---

# Tasks: Depth

**Input**: Design documents from `/specs/021-depth/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Store the depth image and the primitive depth in `src/rdp.zig` (`data-model.md` DepthImage.set, DepthImage.size, PrimitiveDepth.depth)

## Phase 2: Foundational

- [X] T002 Compare before writing a one-cycle rectangle when mode bit 4 is set (`data-model.md` Compare.enable, Compare.update, Compare.pass)

## Phase 3: User Story 1 - Keep the nearer color (Priority: P1)

- [X] T003 [US1] Pin red at depth 1, green at depth 2, and green at depth 0 (`specs/021-depth/contracts/depth.md`)
- [X] T004 [US1] Replace the color and the depth only when the new depth is strictly smaller (`data-model.md` Compare.pass, DepthImage.value) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Leave an equal depth alone (Priority: P1)

- [X] T005 [US2] Pin green at depth 1 leaving red, and the wave 020 rectangle with the compare clear (`specs/021-depth/contracts/depth.md`)
- [X] T006 [US2] Skip the depth image when the compare is clear in `src/rdp.zig` (`data-model.md` Compare.enable) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The fill rectangle still matches. `zig build test` passes

## Dependencies

The image and the depth exist before the compare. No parallel tasks.

## Parallel example

None.

## Implementation strategy

Red surviving a farther green is the MVP. The equal depth and the
wave 020 rectangle follow it.
