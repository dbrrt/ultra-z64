---
description: "Tasks for fill and copy rectangles"
---

# Tasks: RDP rectangles

**Input**: Design documents from `/specs/014-rdp-rect/`

**Tests**: `zig build test`, in `src/rdp.zig`. Earlier pins stay in their own files.

## Phase 1: Setup

- [X] T001 Add `ColorImage`, `FillColor`, `Scissor`, `Cycle`, `Modes`, `Tile`, `TextureImage`, and `TextureMemory` to `src/rdp.zig` (`data-model.md` ColorImage.set, ColorImage.format, ColorImage.size, ColorImage.width, ColorImage.address, FillColor.value, Scissor.ulx, Scissor.uly, Scissor.lrx, Scissor.lry, Cycle.kind, Modes.perspective, Modes.tlut, Modes.alpha_compare, Tile.format, Tile.size, Tile.line, Tile.address, Tile.palette, Tile.clamp_s, Tile.clamp_t, Tile.mirror_s, Tile.mirror_t, Tile.mask_s, Tile.mask_t, Tile.shift_s, Tile.shift_t, TextureImage.set, TextureImage.format, TextureImage.size, TextureImage.width, TextureImage.address, TextureMemory.bytes)

## Phase 2: Foundational

- [X] T002 Apply a traced command before the end write returns, and add the refusal error in `src/rdp.zig` (`specs/014-rdp-rect/research.md`)

## Phase 3: User Story 1 - Present a filled rectangle (Priority: P1)

- [X] T003 [US1] Pin the 8 by 8 red fill, the striped halves, the 32-bit color, the 7.25 edge, the scissor, and row 1 (`specs/014-rdp-rect/contracts/rect.md` Fill fixture)
- [X] T004 [US1] Paint fill mode from `FillColor.value` into `ColorImage` for the pixels `Scissor` keeps (`data-model.md` FillColor.value, ColorImage.size, ColorImage.address, Scissor.lry) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Present a copied rectangle (Priority: P1)

- [X] T005 [US2] Pin the four-texel copy and the flipped 2 by 2 (`specs/014-rdp-rect/contracts/rect.md` Copy fixture)
- [X] T006 [US2] Load 16-bit texels into `TextureMemory.bytes` and copy one texel per pixel (`data-model.md` TextureMemory.bytes, TextureImage.address, Tile.line, Tile.address, Cycle.kind) (depends on T004, T005)

## Phase 5: User Story 3 - Leave everything else unpainted (Priority: P2)

- [X] T007 [US3] Pin a triangle beside a fill, a one-cycle rectangle, a copy-mode fill, a 32-bit copy, a load past texture memory, and a color image outside main memory (`specs/014-rdp-rect/spec.md` User Story 3)
- [X] T008 [US3] Refuse the cases in the contract without painting them. One-cycle rectangles and triangles do not stop the run (`data-model.md` Cycle.kind, Modes.alpha_compare, ColorImage.set) (depends on T006, T007)

## Phase 6: Polish

- [X] T009 The wave 013 fixture, including its sentinel, still matches. `zig build test` passes, including the wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum

## Dependencies

The stored image state exists before either rectangle. Copy uses the
fill path's coverage and scissor. Refusals land after both pictures,
so a bad list cannot change the pinned pixels. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The 8 by 8 red fill is the MVP. The copy fixture follows. Refusals are
last so the wave 013 trace still has a reader that only records.
