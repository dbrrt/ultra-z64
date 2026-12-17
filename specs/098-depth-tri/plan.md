# Implementation Plan: Depth triangle

**Branch**: `098-depth-tri` | **Date**: 2026-12-16 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/098-depth-tri/spec.md`

## Summary

A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The fixture the test builds.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One counted run. No cycle claim.

**Constraints**: No commercial cartridge. An earlier pin still matches. The library does not open a window.

**Scale/Scope**: One pin in `src/rdp.zig` and the window budget in `src/cli.zig`.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The pin follows the behavior the wave names. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The test supplies the bytes. Two runs match. | Pass |
| III. An Unknown Address Is an Error | Physical `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is built in the test. | Pass |
| V. Fixtures Are the Gate | `zig build test` checks the pin. | Pass |
| Product | No C in the library. | Pass |
| Development workflow | The waves this one depends on have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig
src/cli.zig
```

**Structure Decision**: The pin lives next to the earlier triangle fixture it must not change.
