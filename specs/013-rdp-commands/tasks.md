---
description: "Tasks for the RDP command trace"
---

# Tasks: RDP commands

**Input**: Design documents from `/specs/013-rdp-commands/`

**Tests**: `zig build test`, in `src/rdp.zig`. Earlier pins stay in their own files.

## Phase 1: Setup

- [X] T001 Create `src/rdp.zig` with `CommandPort.start`, `Trace.commands`, and `Trace.words` from `data-model.md`, and export it from `src/root.zig`

## Phase 2: Foundational

- [X] T002 Claim the command port, its repeats, and `SpanTest.words` in `src/machine.zig` (`specs/013-rdp-commands/contracts/rdp.md`)

## Phase 3: User Story 1 - Trace the fixture (Priority: P1)

- [X] T003 [US1] Pin the three-command fixture, a second run, and an unchanged byte at `0x100` (`specs/013-rdp-commands/contracts/rdp.md` Fixture)
- [X] T004 [US1] Read a list into `Trace.commands` when `CommandPort.end` is written. `CommandPort.current` then equals the end (`data-model.md` CommandPort.current) (depends on T001, T002, T003)

## Phase 4: User Story 2 - Reject a bad list (Priority: P1)

- [X] T005 [US2] Pin a one-word triangle and a list past the end of main memory (`specs/013-rdp-commands/spec.md` User Story 2)
- [X] T006 [US2] Preflight the source and the command length in `src/rdp.zig`. A failure appends nothing and stops the run (depends on T004, T005)

## Phase 5: User Story 3 - Both processors, freeze, and the interrupt (Priority: P2)

- [X] T007 [US3] Pin a data-memory list, `DisplayInterrupt.pending`, the mode clear, and `CommandPort.freeze` (`data-model.md` DisplayInterrupt.pending, CommandPort.freeze)
- [X] T008 [US3] Honor source select, freeze, and flush in `src/rdp.zig`. `src/rsp.zig` control registers `c8`–`c15` use this port while `src/cpu.zig` is running. `src/mi.zig` mode bit 11 clears the display interrupt (depends on T006, T007)

## Phase 6: Polish

- [X] T009 `CommandPort.pipe_busy` follows full sync (`data-model.md` CommandPort.pipe_busy). The activity counters stay zero. `zig build test` passes, including the earlier pins

## Dependencies

The port exists before the fixture. The bad-list check uses the same
reader. The scalar path comes last. No parallel tasks.

## Parallel example

None. `src/rdp.zig` is on the critical path.

## Implementation strategy

The fixture trace is the MVP. Rejection lands before the scalar path,
so a bad list cannot reach a later wave as a partial rectangle.
