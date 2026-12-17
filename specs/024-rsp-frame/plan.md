# Implementation Plan: RSP frame

**Branch**: `024-rsp-frame` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/024-rsp-frame/spec.md`

## Summary

The test image holds a CPU program that copies a small RSP program
into instruction memory and clears halt. The RSP stores the five fill
commands in its data memory, selects that memory as the command
source, writes the start and the end, and breaks. One blank then
presents the red rectangle. The retired count is 1127.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The fixture image is built in the test. The list lives in RSP data memory.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One 8 by 8 frame. The pin is 1127 retired instructions.

**Constraints**: No triangle. No commercial microcode. The wave 003 pin still matches.

**Scale/Scope**: One RSP program of 28 words and the CPU copy that starts it.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The RSP executes the scalar words. The display processor executes the fill commands. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The test builds the image and passes one blank and a budget. Two runs match. | Pass |
| III. An Unknown Address Is an Error | `0x04900000` stays an error. The program uses the RSP and video windows already mapped. | Pass |
| IV. Boot Code Stays Out of the Tree | The image is built from words in the test. No commercial microcode. | Pass |
| V. Fixtures Are the Gate | The 64 pixels, the count 1127, and the wave 003 pin are `zig build test`. | Pass |
| Product | No C. The RSP instruction set runs. No microcode shortcut. | Pass |
| Development workflow | Depends on 014 and 022, which have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/run.zig    # the fixture image and the one-blank present
```

**Structure Decision**: Scalar stores reach RSP data memory, not main
memory. The list is built there, and the command source is selected
before the end write. The CPU only copies the program, clears halt,
and programs the video registers.
