# Implementation Plan: Depth

**Branch**: `021-depth` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/021-depth/spec.md`

## Summary

A 16-bit depth image and a primitive depth gate the one-cycle
rectangle. A smaller unsigned depth replaces the color and the depth.
An equal or greater depth replaces neither. With the compare clear,
the wave 020 rectangle is unchanged.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The depth image in RDRAM, beside the color image.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: Two rectangles on one 8 by 8 image.

**Constraints**: The compare is unsigned. The wave 020 rectangle still matches.

**Scale/Scope**: Commands `0x3E` and `0x2E`, and mode bits 4 and 5.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The compare is unsigned less-than. The contract names which result writes. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The depth image is memory the caller already owns. Count does not advance. | Pass |
| III. An Unknown Address Is an Error | A depth pixel past RDRAM writes no color. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is words in the test. | Pass |
| V. Fixtures Are the Gate | The three depth pairs and the wave 020 rectangle are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 020, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # depth image, primitive depth, and the compare
```

**Structure Decision**: The compare runs inside the primitive rectangle,
one pixel at a time, before that pixel's color is written.
