# Implementation Plan: RDP Rectangles

**Branch**: `014-rdp-rect` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/014-rdp-rect/spec.md`

## Summary

When a command list is read, fill rectangles and one-texel copy
rectangles write the color image. The presented frame is the video
wave reading that image. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Texture memory is a fixed array on the
display processor. The trace still uses the caller's allocator.

**Storage**: The color image and the texture image are bytes in main
memory. The fixture is bytes in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The fill fixture is 64 pixels. No cycle claim.

**Constraints**: The wave 013 fixture still writes no pixel. A refused
rectangle writes none of its pixels and stops the run. One-cycle
rectangles and triangles write no pixel. Count is unchanged by the
list. No C and no GPU rasterizer.

**Scale/Scope**: Fill and copy coverage, a 4 KiB texture memory, and
Load Block plus Load Tile for 16-bit RGBA.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Coverage, the fill color, and the copy step follow the RDP commands page. A one-cycle rectangle is not painted as a fill. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller supplies the list. Two runs of the same bytes present the same pixels. No wall clock. | Pass |
| III. An Unknown Address Is an Error | A pixel or a texel past main memory writes nothing for that command. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is bytes in the test. | Pass |
| V. Fixtures Are the Gate | The presented pixels and the earlier pins are `zig build test`. | Pass |
| Product | The library still links no C and no GPU rasterizer. Painting is ordinary stores. | Pass |
| Development workflow | Depends on 009 and 013, which have landed. | Pass |

**Post-design re-check**: Passed. The words and the pixels are
[contracts/rect.md](./contracts/rect.md).

## Project Structure

### Documentation (this feature)

```text
specs/014-rdp-rect/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── rect.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── rdp.zig    # paint fill and copy from the command already traced
```

**Structure Decision**: The video presenter already expands the color
image. This wave only writes those bytes. The command port, the trace,
and the machine's address claim stay as wave 013 left them.
