# Implementation Plan: Audio samples

**Branch**: `016-audio` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/016-audio/spec.md`

## Summary

A length write copies 16-bit stereo samples from RDRAM into a buffer
the caller provides. The copy finishes before the write returns. The
sample period and the bit period are stored for the caller, and a read
of those registers returns the remaining length. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The sample buffer is borrowed from the
caller. No audio device is opened.

**Storage**: Samples live in RDRAM until the length write, then in the
caller buffer. The fixture is bytes in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The fixture is 128 bytes. No cycle claim.

**Constraints**: The copy finishes inside the length write. A refused
copy writes none of its bytes. The wave 014 fill still matches. No wall
clock. No C and no audio device.

**Scale/Scope**: Six audio registers, one borrowed buffer, and the
audio interrupt bit.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Address, length, and the two periods keep the bits the audio page names. Reads of the write-only registers return the remaining length. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller provides the sample buffer. Two runs of the same bytes return the same samples. No wall clock and no device. | Pass |
| III. An Unknown Address Is an Error | A copy past RDRAM writes nothing and stops the run. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is bytes in the test. | Pass |
| V. Fixtures Are the Gate | The 128 bytes, the interrupt, and the earlier pins are `zig build test`. | Pass |
| Product | The library still links no C. The command does not play samples. | Pass |
| Development workflow | Depends on 008, which has landed. 015 has landed and this wave does not require it. | Pass |

**Post-design re-check**: Passed. The words and the bytes are
[contracts/audio.md](./contracts/audio.md).

## Project Structure

### Documentation (this feature)

```text
specs/016-audio/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── audio.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── ai.zig       # registers, the copy, and the borrowed buffer
├── machine.zig  # claim 0x04500000 and raise the audio interrupt
└── root.zig     # export the audio interface
```

**Structure Decision**: The parallel and serial interfaces already
finish a copy inside the length write and then raise an interrupt bit.
Audio follows that path. The video presenter and the command stay as
they are.
