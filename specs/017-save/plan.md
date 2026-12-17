# Implementation Plan: Cartridge save

**Branch**: `017-save` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/017-save/spec.md`

## Summary

The caller lends the save bytes and names EEPROM, SRAM, or Flash, or
passes none and the header byte at offset `0x18` names it. EEPROM moves
one 8-byte block through joybus. SRAM is a flat window at physical
`0x08000000`. Flash programs a 128-byte page. An unknown kind fails
before any save byte changes. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The save slice is borrowed from the
caller. No file is opened.

**Storage**: The caller's slice. The fixture bytes live in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: One byte per kind. No cycle claim.

**Constraints**: An unknown kind or a wrong length writes nothing. The
wave 014 fill still matches. No wall clock. No C and no save file.

**Scale/Scope**: Three kinds, one borrowed slice, the joybus EEPROM
commands, and the cartridge-bus window.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | EEPROM uses joybus `0x04` and `0x05`. SRAM is the flat window. Flash uses the page buffer and the four command words. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller provides the slice and the kind. Two attaches of the same bytes return the same byte. No path and no wall clock. | Pass |
| III. An Unknown Address Is an Error | With no save attached, `0x08000000` stays unmapped. `0x04900000` stays an error. A refused EEPROM block writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is bytes in the test. No commercial save is checked in. | Pass |
| V. Fixtures Are the Gate | The three bytes, the unknown kind, and the earlier pins are `zig build test`. | Pass |
| Product | The library still links no C. The command does not open a save path. | Pass |
| Development workflow | Depends on 008, which has landed. 015 and 016 have landed and this wave does not require them. | Pass |

**Post-design re-check**: Passed. The kinds and the bytes are
[contracts/save.md](./contracts/save.md).

## Project Structure

### Documentation (this feature)

```text
specs/017-save/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── save.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── save.zig     # kind, lengths, EEPROM block, SRAM window, Flash page
├── si.zig       # joybus commands 0x04 and 0x05 when the kind is EEPROM
├── machine.zig  # attach the slice and claim 0x08000000
└── root.zig     # export the save interface
```

**Structure Decision**: The serial interface already runs a joybus
block when PIF byte 63 is 1. EEPROM is two more commands on that
block. SRAM and Flash claim the cartridge-bus window only after the
caller attaches a slice, so an unattached machine still faults
`0x08000000`.
