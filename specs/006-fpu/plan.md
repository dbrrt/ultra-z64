# Implementation Plan: Floating-point unit

**Branch**: `006-fpu` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/006-fpu/spec.md`

## Summary

Interpret the VR4300 floating-point instructions with IEEE operations
for the cases the chip implements, and raise unimplemented on
denormals. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Arithmetic uses the standard library's
IEEE floats where the operation is one the VR4300 implements. Denormals
are detected before that call.

**Storage**: 32 registers and one control word on the machine.

**Testing**: `zig build test`. Expected bits are literals in the test.
See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: Correct bit patterns. No throughput target.

**Constraints**: No flush-to-zero. FR selects the register file layout.
Coprocessor disabled raises coprocessor unusable through wave 004.

**Scale/Scope**: The instructions in the contract.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Implemented operations match IEEE for the VR4300's supported cases. Denormals raise unimplemented. | Pass |
| II. The Caller Owns the Cartridge and the Budget | No new external input. | Pass |
| III. An Unknown Address Is an Error | Floating-point loads use the bus. | Pass |
| IV. Boot Code Stays Out of the Tree | Fixture bytes are in the test. | Pass |
| V. Fixtures Are the Gate | Bit patterns are literals. Wave 003 still matches. | Pass |
| Product | No C math library. | Pass |
| Development workflow | Depends on 004. Does not require 005. | Pass |

**Post-design re-check**: Passed. The instruction list is
[contracts/fpu.md](./contracts/fpu.md).

## Project Structure

### Documentation (this feature)

```text
specs/006-fpu/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── fpu.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── cop1.zig             # registers, IEEE ops, denormal check
```

**Structure Decision**: `cpu.zig` dispatches coprocessor 1 encodings to
`cop1.zig`. A denormal check runs before any arithmetic.

## Complexity Tracking

No constitution violation. The standard library supplies IEEE arithmetic.
The denormal rejection is the part the standard library would not do on
its own, and it stays in this file.
