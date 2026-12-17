# Implementation Plan: RSP texture rectangle

**Branch**: `030-rsp-tex` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/030-rsp-tex/spec.md`

## Summary

The fixture image carries an RSP program and four texels. The main
processor copies the program, clears halt, and programs the video
interface the way the fill-frame wave does. The RSP multiplies, takes
a likely branch, writes the mode word with a partial store, stores the
rest of the wave 028 list, and starts the display processor. One blank
retires 1215 instructions.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The fixture image, RSP data memory, and the color image at `0x1000`.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One blank. The retired count is 1215. No cycle claim.

**Constraints**: No triangle. No commercial microcode. The wave 024 count stays 1127.

**Scale/Scope**: One fixture image beside the fill-frame image.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The program uses only encodings earlier waves retire. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller passes the image and the budget. Two runs match. | Pass |
| III. An Unknown Address Is an Error | Physical `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The image is built in the test. The texels are four words, not a commercial texture. | Pass |
| V. Fixtures Are the Gate | The row, the count 1215, and the wave 024 rectangle are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 024, 025, 026, 027, and 028, which have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/run.zig    # the fixture image
```

**Structure Decision**: The partial store writes the high half of the
one-cycle mode word, so the new encodings are on the path that paints.
The texels sit past the program in the image, at the texture address
the list names.
