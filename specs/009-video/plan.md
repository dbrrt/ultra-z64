# Implementation Plan: Video

**Branch**: `009-video` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/009-video/spec.md`

## Summary

Present a blank, 16-bit, or 32-bit frame from RDRAM, and raise the
video interrupt through the MIPS interface onto the CPU's RCP line.
Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The frame is returned in a caller-provided buffer. Video
and MI registers live on the machine.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library. No window and no new command.

**Performance Goals**: An 8 by 8 fixture. The present walks each pixel
once.

**Constraints**: Non-identity scales error. Pixel sizes other than 0,
2, and 3 error. No resampling, gamma, or interlace.

**Scale/Scope**: One present function and one interrupt bit.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Field positions match the video interface. The mask register uses the paired set and clear bits. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller provides the frame buffer. | Pass |
| III. An Unknown Address Is an Error | Unimplemented scales error. `0x04900000` stays unmapped. | Pass |
| IV. Boot Code Stays Out of the Tree | The pattern is test bytes. | Pass |
| V. Fixtures Are the Gate | Pixel pin and one interrupt. | Pass |
| Product | No window in this wave. | Pass |
| Development workflow | Depends on 002 and 004. | Pass |

**Post-design re-check**: Passed. The register map is
[contracts/vi.md](./contracts/vi.md).

## Project Structure

### Documentation (this feature)

```text
specs/009-video/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── vi.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── vi.zig               # registers and present
└── mi.zig               # interrupt bits and mask pairs
```

**Structure Decision**: `mi.zig` is the only place that sets Cause bit
10. Devices call it when their finish bit rises. The timer stays on
Cause bit 15 in `cop0.zig`.

## Complexity Tracking

No constitution violation.
