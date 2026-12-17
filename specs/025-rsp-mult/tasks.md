---
description: "Tasks for RSP multiply, divide, and the shifts the scalar wave left stopped"
---

# Tasks: RSP multiply

**Input**: Design documents from `/specs/025-rsp-mult/`

**Tests**: `zig build test`, in `src/rsp.zig`.

## Phase 1: Setup

- [X] T001 Add HI and LO on the RSP in `src/rsp.zig` (`data-model.md` Product.lo, Product.hi)

## Phase 2: Foundational

- [X] T002 Multiply and divide into those halves in `src/rsp.zig` (`data-model.md` Product.signed, Quotient.lo, Quotient.hi, Quotient.zero, Quotient.overflow)

## Phase 3: User Story 1 - Multiply and divide (Priority: P1)

- [X] T003 [US1] Pin the product, the quotient, division by zero, and a second run (`specs/025-rsp-mult/contracts/multiply.md`)
- [X] T004 [US1] Retire MULT, MULTU, DIV, DIVU, and the moves to and from HI and LO (`data-model.md` Product, Quotient) (depends on T001, T002, T003)

## Phase 4: User Story 2 - A shift with rs set (Priority: P1)

- [X] T005 [US2] Pin a shift of 1 by 4 with rs set and with rs clear, and the wave 011 sum (`specs/025-rsp-mult/contracts/multiply.md`)
- [X] T006 [US2] Retire SLL, SRL, and SRA when rs is nonzero (`data-model.md` Shift.amount, Shift.kind) (depends on T005)

## Phase 5: Polish

- [X] T007 The wave 011 sum is 5. `zig build test` passes

## Dependencies

The halves exist before the picture is pinned. No parallel tasks.

## Parallel example

None. `src/rsp.zig` is on the critical path.

## Implementation strategy

The signed product is the MVP. The quotient, the zero divisor, and the
shift follow it. The wave 011 pin stays 5.
