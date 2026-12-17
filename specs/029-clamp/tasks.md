---
description: "Tasks for clamp with mask 0"
---

# Tasks: Clamp

**Input**: Design documents from `/specs/029-clamp/`

**Tests**: `zig build test`, in `src/rdp.zig`.

## Phase 1: Setup

- [X] T001 Store the tile size in `src/rdp.zig` (`data-model.md` Edge.sl, Edge.tl, Edge.sh, Edge.th)

## Phase 2: Foundational

- [X] T002 Move an out-of-range sample to the edge in `src/rdp.zig` (`data-model.md` Clamp.sample, Edge.order)

## Phase 3: User Story 1 - Repeat the edge (Priority: P1)

- [X] T003 [US1] Pin red, green, green (`specs/029-clamp/contracts/clamp.md`)
- [X] T004 [US1] Accept clamp with mask 0 on a texture rectangle (`data-model.md` Clamp.enable, Clamp.sample) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Refuse mirror (Priority: P1)

- [X] T005 [US2] Pin a mirrored tile that leaves the first pixel unchanged, and the unclamped row (`specs/029-clamp/contracts/clamp.md`)
- [X] T006 [US2] Refuse mirror, a nonzero mask, and a nonzero shift before a write (`data-model.md` Clamp.refused) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 The wave 028 row still matches. `zig build test` passes

## Dependencies

The edge exists before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The repeated green pixel is the MVP. The mirror refusal follows. The wave 028 pin stays.
