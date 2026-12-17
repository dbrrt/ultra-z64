---
description: "Tasks for a one-cycle primitive-color rectangle"
---

# Tasks: Primitive color

**Input**: Design documents from `/specs/020-primitive/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Store the primitive color from command `0x3A` in `src/rdp.zig` (`data-model.md` Primitive.set, Primitive.red, Primitive.green, Primitive.blue)

## Phase 2: Foundational

- [X] T002 Paint command `0x36` in one-cycle mode from that color, and write nothing in two-cycle mode (`data-model.md` Rectangle.cycle, Rectangle.shape, Rectangle.image)

## Phase 3: User Story 1 - Paint the red rectangle (Priority: P1)

- [X] T003 [US1] Pin 64 red pixels from primitive red (`specs/020-primitive/contracts/primitive.md`)
- [X] T004 [US1] Pack the top 5 bits with the alpha bit clear in `src/rdp.zig` (`data-model.md` Primitive.red, Primitive.green, Primitive.blue) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Leave a pixel outside, and skip a triangle (Priority: P1)

- [X] T005 [US2] Pin the green pixel, the red neighbor, and a triangle that writes nothing (`specs/020-primitive/contracts/primitive.md`)
- [X] T006 [US2] Keep triangles and texture rectangles unpainted in `src/rdp.zig` (`data-model.md` Rectangle.shape) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The fill rectangle still matches. `zig build test` passes

## Dependencies

The color is stored before the rectangle paints. No parallel tasks.

## Parallel example

None.

## Implementation strategy

The red rectangle is the MVP. The green pixel and the untouched
triangle follow it. The fill pin stays green.
