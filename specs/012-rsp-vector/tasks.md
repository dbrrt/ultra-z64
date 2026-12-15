---
description: "Tasks for the RSP vector unit"
---

# Tasks: RSP vector

**Input**: Design documents from `/specs/012-rsp-vector/`

**Tests**: `zig build test`, in `src/rsp.zig`. The wave 011 scalar pins stay in that file.

## Phase 1: Setup

- [X] T001 Add `src/vu.zig` with `VectorFile.v0–v31`, `VectorFile.accumulator`, `VectorFile.vco`, `VectorFile.vcc`, and `VectorFile.vce` from `data-model.md`, and call it from `src/rsp.zig`

## Phase 2: User Story 1 - Add two vectors (Priority: P1)

- [X] T002 [US1] Pin the quad load, add, and quad store fixture in `src/rsp.zig`, including a second run (`specs/012-rsp-vector/contracts/vector.md` Fixture)
- [X] T003 [US1] Retire quad load, vector add, and quad store in `src/vu.zig` so T002 passes (depends on T001, T002)

## Phase 3: User Story 2 - Multiply and broadcast (Priority: P1)

- [X] T004 [US2] Pin the fractional multiply, the most-negative product, a broadcast add, and a one-lane move in `src/rsp.zig` (`specs/012-rsp-vector/spec.md` User Story 2)
- [X] T005 [US2] Retire the compute encodings in `contracts/vector.md`, including the element selector and `VectorFile.accumulator` (depends on T003, T004)

## Phase 4: User Story 3 - Keep the scalar machine (Priority: P2)

- [X] T006 [US3] A listed vector encoding retires. A scalar encoding the contract does not list still stops. `zig build test` passes, including the wave 011 scalar fixture and the wave 010 rectangle (`specs/012-rsp-vector/spec.md` FR-006)

## Dependencies

The vector file comes first, then the fixture, then the rest of the encodings. No parallel tasks: `src/vu.zig` and `src/rsp.zig` share the dispatch.
