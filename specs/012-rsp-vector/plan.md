# Implementation Plan: RSP Vector

**Branch**: `012-rsp-vector` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/012-rsp-vector/spec.md`

## Summary

Add the RSP vector file, accumulator, and compare flags beside the
scalar unit. Vector compute, load, and store encodings retire. The
fixture is words in the test. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Reciprocal tables are computed in this
file. No assembler and no third-party emulator.

**Storage**: Vector state lives on the RSP beside DMEM.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The fixture retires a handful of vector
instructions. No cycle-accurate claim.

**Constraints**: A listed encoding retires. An unlisted encoding stops.
Scalar behavior from wave 011 stays. Count still advances only for the
main processor.

**Scale/Scope**: The vector encodings in the contract.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Each listed vector encoding matches the contract. Unlisted encodings stop. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller supplies the bytes and the instruction count. | Pass |
| III. An Unknown Address Is an Error | Vector memory traffic stays inside data memory. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture words are written in the test. | Pass |
| V. Fixtures Are the Gate | The sum, the multiply, and the earlier pins match. | Pass |
| Product | No new dependency. The reciprocal tables are named here. | Pass |
| Development workflow | Depends on 011. | Pass |

**Post-design re-check**: Passed. The encodings are
[contracts/vector.md](./contracts/vector.md).

## Project Structure

### Documentation (this feature)

```text
specs/012-rsp-vector/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── vector.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── vu.zig               # vector file, accumulator, loads and stores
└── rsp.zig              # dispatch of COP2, LWC2, and SWC2
```

**Structure Decision**: `vu.zig` holds the vector state and the lane
operations. `rsp.zig` dispatches the three opcodes and keeps the scalar
path.

## Complexity Tracking

The reciprocal and reciprocal-square-root tables are in this repository
because the standard library does not provide the RSP fixed-point
steps. No other dependency is added.
