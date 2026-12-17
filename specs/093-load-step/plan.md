# Implementation Plan: Load step

**Branch**: `093-load-step` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/093-load-step/spec.md`

## Summary

Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The fixture the test builds.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One counted run. No cycle claim.

**Constraints**: No commercial cartridge. An earlier pin still matches.

**Scale/Scope**: One pin in `src/rdp.zig`.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The pin follows the behavior the wave names. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The test supplies the bytes. Two runs match. | Pass |
| III. An Unknown Address Is an Error | Physical `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is built in the test. | Pass |
| V. Fixtures Are the Gate | `zig build test` checks the pin. | Pass |
| Product | No C. | Pass |
| Development workflow | The waves this one depends on have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig
```

**Structure Decision**: The pin lives next to the earlier fixture it must not change.
