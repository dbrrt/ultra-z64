# Implementation Plan: Live window

**Branch**: `097-live-window` | **Date**: 2026-12-16 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/097-live-window/spec.md`

## Summary

Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. AppKit stays on the command.

**Storage**: The fixture the test builds.

**Testing**: `zig build test`. The library test does not open a window.

**Target Platform**: Host library. The macOS command shows the frames.

**Project Type**: Library.

**Performance Goals**: One counted run. No cycle claim.

**Constraints**: No commercial cartridge. An earlier pin still matches. The library links no window framework.

**Scale/Scope**: One pin in `src/run.zig` and the key map in `src/window.zig`.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The pin follows the behavior the wave names. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The test supplies the bytes. Two runs match. | Pass |
| III. An Unknown Address Is an Error | Physical `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is built in the test. | Pass |
| V. Fixtures Are the Gate | `zig build test` checks the pin. | Pass |
| Product | The library links no C. AppKit stays on the command. | Pass |
| Development workflow | The waves this one depends on have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/run.zig
src/window.zig
src/window_mac.zig
src/cli.zig
```

**Structure Decision**: The pin lives next to the earlier fixture it must not change.
