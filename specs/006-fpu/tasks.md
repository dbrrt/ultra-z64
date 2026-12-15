---
description: "Tasks for the floating-point unit"
---

# Tasks: Floating-point unit

**Input**: Design documents from `/specs/006-fpu/`

**Tests**: `zig build test`, in `src/cpu.zig` and `src/cop1.zig`.

## Phase 1: Setup

- [X] T001 Create `src/cop1.zig` and a `Cop1` field on `Cpu` (`specs/006-fpu/plan.md`)

## Phase 2: Foundational

- [X] T002 Store `data-model.md` `File.f0–f31`, `File.fir` (`0x00000B00`), and `File.fcsr`. FR is `File.fr`, Status bit 26. Odd singles use the high half of the even register when FR is clear

## Phase 3: User Story 1 - Compute a double (Priority: P1)

- [X] T003 [US1] Pin 1.0 + 2.0, 1.0 / 2.0, and a quiet NaN add in `src/cpu.zig` (`specs/006-fpu/contracts/fpu.md` Fixture bits)
- [X] T004 [US1] Implement ADD, SUB, MUL, DIV, SQRT, ABS, MOV, NEG, conversions, and compares in `src/cop1.zig` with host IEEE for supported values (depends on T002, T003)

## Phase 4: User Story 2 - Branch on a compare (Priority: P1)

- [X] T005 [US2] Pin a taken `BC1T` and an untaken `BC1FL` in `src/cpu.zig`
- [X] T006 [US2] Honor `data-model.md` `Condition` and the wave 003 delay-slot rule for BC1T, BC1F, BC1TL, and BC1FL (depends on T004, T005)

## Phase 5: User Story 3 - Reject a denormal (Priority: P1)

- [X] T007 [US3] Pin a denormal add with the unimplemented enable set, destination unchanged, ExcCode 15
- [X] T008 [US3] Raise unimplemented before the arithmetic. Enable bit 21 takes the general vector; otherwise the destination stays unchanged and the cause bit remains (depends on T006, T007)

## Phase 6: Polish

- [X] T009 Loads, stores, and moves use the existing bus. CFC1/CTC1 accept FIR and FCSR only
- [X] T010 The wave 003 fixture still matches. `zig build test` passes

## Dependencies

Setup, then the file, then arithmetic, branches, and denormals. No parallel tasks.
