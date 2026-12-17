# Implementation Plan: Window

**Branch**: `018-window` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/018-window/spec.md`

## Summary

The command already opens an AppKit window on macOS. This wave pins
the pixels that window shows: the wave 010 rectangle, nearest-neighbor
scaled toward 640. An empty frame opens nothing. Any other system
prints `ultra64: cannot open a window`. The library does not import
the window.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: AppKit and libc, on the macOS command only.

**Storage**: None. The pixels are the presented frame.

**Testing**: `zig build test`. The test samples pixels and does not
open a window. See [quickstart.md](./quickstart.md).

**Target Platform**: The command. The library has no window code.

**Project Type**: Command pin on top of the library.

**Performance Goals**: One 8 by 8 frame. No cycle claim.

**Constraints**: The library links no window framework. Tests do not
open a window. The wave 010 rectangle still matches.

**Scale/Scope**: One sampler shared by the test and the macOS bitmap.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The window shows a frame the library already presented. It does not rasterize. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The rectangle bytes and the budget are unchanged. | Pass |
| III. An Unknown Address Is an Error | No new address. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is the in-repository rectangle. | Pass |
| V. Fixtures Are the Gate | The sampled pixels are `zig build test`. The test does not open a window. | Pass |
| Product | The library links no AppKit. The macOS command may. | Pass |
| Development workflow | Depends on 010, which has landed. | Pass |

**Post-design re-check**: Passed. The pixels are
[contracts/window.md](./contracts/window.md).

## Project Structure

### Documentation (this feature)

```text
specs/018-window/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── window.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── window.zig      # scale, sampler, empty and non-macOS refusal
├── window_mac.zig  # AppKit presenter, command only
└── cli.zig         # the pin, and the refusal line
```

**Structure Decision**: The scale lives in `window.zig`, which the
command imports and the library does not. The macOS file only presents
the bitmap that scale produces.
