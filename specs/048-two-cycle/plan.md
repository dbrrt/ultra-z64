# Implementation Plan: Two-cycle blend

**Branch**: `048-two-cycle` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/048-two-cycle/spec.md`

## Summary

Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.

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
