---
description: "Tasks for audio samples returned to the caller"
---

# Tasks: Audio samples

**Input**: Design documents from `/specs/016-audio/`

**Tests**: `zig build test`, in `src/ai.zig` and `src/machine.zig`. Earlier pins stay in their own files.

## Phase 1: Setup

- [X] T001 Add `Transfer` and `SampleBuffer` to `src/ai.zig` (`data-model.md` Transfer.address, Transfer.length, Transfer.enable, Transfer.period, Transfer.bit_period, Transfer.interrupt, SampleBuffer.bytes, SampleBuffer.used)

## Phase 2: Foundational

- [X] T002 Claim the six audio words in `src/machine.zig` and export the interface from `src/root.zig`. Pending bit 2 follows `Transfer.interrupt` (`data-model.md` Transfer.interrupt)

## Phase 3: User Story 1 - Return one buffer of samples (Priority: P1)

- [X] T003 [US1] Pin the 128-byte copy (`specs/016-audio/contracts/audio.md` Fixture)
- [X] T004 [US1] Copy on a length write and leave busy and full clear (`data-model.md` Transfer.address, Transfer.length, Transfer.enable, SampleBuffer.bytes, SampleBuffer.used, Status.full, Status.busy) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Report the rate and acknowledge the interrupt (Priority: P1)

- [X] T005 [US2] Pin period 1103, bit period 15, the length mirror, and a status write that keeps the samples (`specs/016-audio/contracts/audio.md` Registers)
- [X] T006 [US2] Store the periods, mirror the remaining length, and clear the interrupt on a status write (`data-model.md` Transfer.period, Transfer.bit_period, Transfer.interrupt, Status.enabled, Status.constants, Status.clocks) (depends on T004, T005)

## Phase 5: User Story 3 - Refuse a copy that does not fit (Priority: P2)

- [X] T007 [US3] Pin a disabled length and a length past memory (`specs/016-audio/spec.md` User Story 3)
- [X] T008 [US3] Copy nothing for those cases, and stop the run when the range does not fit (`data-model.md` Transfer.length, Transfer.enable, SampleBuffer.used) (depends on T004, T007)

## Phase 6: Polish

- [X] T009 The wave 014 fill still matches. `zig build test` passes, including the wave 003 pin and physical `0x04900000`

## Dependencies

The registers exist before any copy. The 128-byte pin is copied before
the rate and the refusals. No parallel tasks.

## Parallel example

None. `src/ai.zig` and `src/machine.zig` are on the critical path.

## Implementation strategy

The 128-byte copy is the MVP. The rate report and the interrupt
acknowledge follow it. Refusals are last, so a bad length cannot change
the fixture bytes. The wave 014 fill stays green throughout.
