---
description: "Tasks for one half blend of the primitive color and the stored pixel"
---

# Tasks: Blend

**Input**: Design documents from `/specs/023-blend/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Name mode bit 6 as the blend enable in `src/rdp.zig` (`data-model.md` Blend.enable)

## Phase 2: Foundational

- [X] T002 Expand a stored 16-bit pixel and add the half sum in `src/rdp.zig` (`data-model.md` Blend.memory, Blend.sum, Blend.stored)

## Phase 3: User Story 1 - Blend red with green at half (Priority: P1)

- [X] T003 [US1] Pin 64 pixels of `(123, 123, 0, 0)` and a second run (`specs/023-blend/contracts/blend.md`)
- [X] T004 [US1] Write the packed half sum when mode bit 6 is set (`data-model.md` Blend.enable, Blend.sum, Blend.stored) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Leave the rest of the picture alone (Priority: P1)

- [X] T005 [US2] Pin the one-pixel blend and the unblended red rectangle (`specs/023-blend/contracts/blend.md`)
- [X] T006 [US2] Leave a pixel outside the rectangle unread, and skip the blend when bit 6 is clear (`data-model.md` Blend.enable, Rectangle) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The fill rectangle still matches. `zig build test` passes

## Dependencies

The equation exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The 64-pixel triple is the MVP. The outside pixel and the unblended
rectangle follow it. The wave 020 pin stays green.
