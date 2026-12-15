---
description: "Tasks for the RSP scalar unit"
---

# Tasks: RSP scalar

**Input**: Design documents from `/specs/011-rsp-scalar/`

**Tests**: `zig build test`, in `src/rsp.zig`. The wave 003 and wave 010 pins stay in their own files.

## Phase 1: Setup

- [X] T001 Create `src/rsp.zig` with `DataMemory.bytes`, `InstructionMemory.bytes`, `ScalarFile.r`, and `ProgramCounter.pc` from `data-model.md`, and export it from `src/root.zig`

## Phase 2: Foundational

- [X] T002 Claim the data and instruction windows and the named registers in `src/machine.zig`. A word outside those windows, and `0x04900000`, still error (`specs/011-rsp-scalar/contracts/rsp.md`)

## Phase 3: User Story 1 - Scalar sum (Priority: P1)

- [X] T003 [US1] Pin the five-instruction fixture and a second run (`specs/011-rsp-scalar/contracts/rsp.md` Fixture). `ScalarFile.r0` reads as zero (`data-model.md` ScalarFile.r0)
- [X] T004 [US1] Retire the scalar encodings in `src/rsp.zig`. Register 0 ignores writes. The program counter wraps. Break sets `Status.halted` and `Status.broke` (`data-model.md`) (depends on T001, T003)

## Phase 4: User Story 2 - Scalar rules (Priority: P1)

- [X] T005 [US2] Pin a taken delay slot, a branch in a delay slot, a missing opcode, a vector opcode, a wrapping add, and a misaligned load (`specs/011-rsp-scalar/spec.md` User Story 2)
- [X] T006 [US2] Honor those rules in `src/rsp.zig`. A not-taken branch still runs its slot. Add and subtract wrap (depends on T004, T005)

## Phase 5: User Story 3 - Transfer, semaphore, and the run (Priority: P2)

- [X] T007 [US3] Pin the eight-byte round trip, the two-row skip, the rejected transfer, `Semaphore.bit`, and interrupt-on-break (`data-model.md` Transfer, Semaphore, Status.intbreak)
- [X] T008 [US3] Finish a transfer inside the length write in `src/rsp.zig`. `Transfer.row_bytes`, `Transfer.rows`, and `Transfer.skip` follow `data-model.md`. Pending address writes stay hidden until that write (depends on T002, T007)
- [X] T009 [US3] In `src/cpu.zig`, retire one scalar instruction after each retired main instruction while `Status.halted` is clear. Four main instructions retire four scalar instructions. `src/mi.zig` keeps the RSP interrupt at pending bit 0 (depends on T004, T008)

## Phase 6: Polish

- [X] T010 `SP_PC` while running stops the run and leaves `ProgramCounter.pc` unchanged (`data-model.md` ProgramCounter.pc). `Status.sstep` halts after one opcode. `Status.signals` are the eight flags. `zig build test` passes, including the wave 003 pin and the wave 010 rectangle

## Dependencies

Setup, then the windows, then the fixture, then the rest of the scalar
set, then transfers, then the main-processor coupling. No parallel
tasks: `src/rsp.zig` is on the critical path.

## Parallel example

None. T003 and T005 write pins in the same file as the interpreter.

## Implementation strategy

The fixture sum is the MVP. User story 2 can land before the transfer.
User story 3 is what lets a later run move bytes and advance the RSP.
