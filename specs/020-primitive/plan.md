# Implementation Plan: Primitive color

**Branch**: `020-primitive` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/020-primitive/spec.md`

## Summary

A one-cycle fill-rectangle command paints the primitive color into a
16-bit color image. The color is the top 5 bits of each channel with
the alpha bit clear. A triangle still writes nothing. Two-cycle mode
still writes nothing.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The color image in RDRAM.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One 8 by 8 rectangle.

**Constraints**: No texel read. The fill pin still matches.

**Scale/Scope**: Command `0x3A` and the one-cycle path of command `0x36`.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | One-cycle mode uses the primitive color. The rectangle coverage is the one the fill pin already uses. | Pass |
| II. The Caller Owns the Cartridge and the Budget | No new caller input. Count does not advance. | Pass |
| III. An Unknown Address Is an Error | A rectangle that does not fit is refused and writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is words in the test. | Pass |
| V. Fixtures Are the Gate | The red rectangle and the green pixel are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 014, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # primitive color and the one-cycle rectangle
```

**Structure Decision**: The fill rectangle's coverage is reused. Only
the color source changes, and only in one-cycle mode.
