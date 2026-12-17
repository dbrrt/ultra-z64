---
description: "Tasks for one textured triangle"
---

# Tasks: Textured triangles

**Input**: Design documents from `/specs/015-rdp-texture/`

**Tests**: `zig build test`, in `src/rdp.zig`. Earlier pins stay in their own files.

## Phase 1: Setup

- [X] T001 Add `Triangle` to `src/rdp.zig` (`data-model.md` Triangle.lft, Triangle.tile, Triangle.yh, Triangle.ym, Triangle.yl, Triangle.xh, Triangle.xm, Triangle.xl, Triangle.dxhdy, Triangle.dxmdy, Triangle.dxldy, Triangle.s, Triangle.dsdx, Triangle.dsdy, Triangle.t, Triangle.dtdx, Triangle.dtdy, Triangle.span_limit)

## Phase 2: Foundational

- [X] T002 Keep a non-textured, shaded, or depth triangle unpainted, and refuse a triangle unless `Cycle.kind` is 0 and `ColorImage` is 16-bit RGBA (`data-model.md` Cycle.kind, ColorImage.set, ColorImage.format, ColorImage.size)

## Phase 3: User Story 1 - Present one textured triangle (Priority: P1)

- [X] T003 [US1] Pin the 2 by 2 triangle (`specs/015-rdp-texture/contracts/triangle.md` Triangle fixture)
- [X] T004 [US1] Walk whole-pixel edges and write the nearest texel after every covered pixel fits in `Triangle.span_limit` (`data-model.md` Triangle.yh, Triangle.yl, Triangle.s, Triangle.dsdx, Triangle.dtdy, Triangle.span_limit) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Keep the previous pictures (Priority: P1)

- [X] T005 [US2] Confirm the wave 014 fill, the wave 014 copy, and a depth triangle (`specs/015-rdp-texture/spec.md` User Story 2)

## Phase 5: User Story 3 - Refuse a triangle this wave cannot sample (Priority: P2)

- [X] T006 [US3] Pin a fractional edge and a 65-pixel triangle (`specs/015-rdp-texture/contracts/triangle.md` Refusals)
- [X] T007 [US3] Refuse those cases, and refuse perspective, a palette lookup, and alpha compare, without painting them (`data-model.md` Modes.perspective, Modes.tlut, Modes.alpha_compare, Triangle.span_limit) (depends on T004, T006)

## Phase 6: Polish

- [X] T008 The wave 014 fill and copy still match. `zig build test` passes, including the wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum

## Dependencies

The triangle fields exist before either picture. The pin is painted
before refusals, so a bad list cannot change the four texels. No
parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The 2 by 2 triangle is the MVP. Wave 014 pictures stay green while it
lands. Refusals are last. If the pin does not match, the wave stops
and triangles stay unpainted.
