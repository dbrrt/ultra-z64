---
description: "Tasks for EEPROM, SRAM, and Flash borrowed from the caller"
---

# Tasks: Cartridge save

**Input**: Design documents from `/specs/017-save/`

**Tests**: `zig build test`, in `src/save.zig`, `src/si.zig`, and `src/machine.zig`. Earlier pins stay in their own files.

## Phase 1: Setup

- [X] T001 Add `Selection`, `Save`, `Eeprom`, `Sram`, and `Flash` to `src/save.zig` (`data-model.md` Selection.kind, Selection.header, Save.bytes, Eeprom.block, Sram.address, Flash.mode, Flash.page, Flash.buffer)

## Phase 2: Foundational

- [X] T002 Attach the borrowed slice from `src/machine.zig` and export the interface from `src/root.zig`. Kind `0x00` reads the header byte. A bad kind or a bad length leaves the slice unchanged (`data-model.md` Selection.kind, Selection.header, Save.bytes)

## Phase 3: User Story 1 - EEPROM through joybus (Priority: P1)

- [X] T003 [US1] Pin block 0 with first byte `0xA5`, and a block of 64 that changes nothing (`specs/017-save/contracts/save.md` EEPROM)
- [X] T004 [US1] Accept joybus `0x04` and `0x05` in `src/si.zig` when the kind is EEPROM (`data-model.md` Eeprom.block) (depends on T001, T002, T003)

## Phase 4: User Story 2 - SRAM on the cartridge bus (Priority: P1)

- [X] T005 [US2] Pin a store of `0xA5` at the first SRAM byte and a second attach of the same slice (`specs/017-save/contracts/save.md` SRAM)
- [X] T006 [US2] Map the SRAM window from `src/machine.zig` (`data-model.md` Sram.address) (depends on T002, T005)

## Phase 5: User Story 3 - Flash through a page program (Priority: P1)

- [X] T007 [US3] Pin page 0 programmed from a page buffer whose first byte is `0xA5`, and the status word `0x11118001` (`specs/017-save/contracts/save.md` Flash)
- [X] T008 [US3] Keep Flash stores in the page buffer until program, and claim the window from `src/machine.zig` (`data-model.md` Flash.mode, Flash.page, Flash.buffer) (depends on T002, T007)

## Phase 6: User Story 4 - An unknown kind changes nothing (Priority: P2)

- [X] T009 [US4] Pin kind `0x04` and a SRAM slice of the wrong length (`specs/017-save/spec.md` User Story 4)
- [X] T010 [US4] Fail those attaches before any save byte changes, and leave `0x08000000` unmapped when nothing is attached (`data-model.md` Selection.kind, Save.bytes) (depends on T002, T009)

## Phase 7: Polish

- [X] T011 The wave 014 fill still matches. `zig build test` passes, including the wave 003 pin and physical `0x04900000`

## Dependencies

The kind and the slice exist before any byte is written. EEPROM, SRAM,
and Flash can be checked in that order. The unknown kind is last, so a
refusal cannot look like a successful pin. No parallel tasks.

## Parallel example

None. `src/save.zig`, `src/si.zig`, and `src/machine.zig` are on the
critical path.

## Implementation strategy

The three read-backs are the MVP. The unknown kind follows them, so a
bad attach cannot change the fixture bytes. The wave 014 fill stays
green throughout.
