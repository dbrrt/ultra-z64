# Implementation Plan: DP sync

**Branch**: `019-dp-sync` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/019-dp-sync/spec.md`

## Summary

Pipe sync (`0x27`) and full sync (`0x29`) clear busy before the end
write returns. Full sync sets the DP interrupt. Any other command sets
busy. Fill and copy rectangles are unchanged.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The command list in RDRAM or DMEM.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: The sync is done when the write returns.

**Constraints**: No wall clock. The fill rectangle still matches.

**Scale/Scope**: Two opcodes and status bit 5.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Pipe sync and full sync complete in the end write. Full sync raises the DP interrupt. | Pass |
| II. The Caller Owns the Cartridge and the Budget | No new caller input. Count does not advance. | Pass |
| III. An Unknown Address Is an Error | `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is words in the test. | Pass |
| V. Fixtures Are the Gate | Busy, the interrupt, and the fill are `zig build test`. | Pass |
| Product | No C and no new device. | Pass |
| Development workflow | Depends on 013 and 014, which have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # clear busy on 0x27 and 0x29, set the DP bit on 0x29
```

**Structure Decision**: The end write already runs the list before it
returns. The sync opcodes only change busy and the interrupt.
