# Implementation Plan: Run

**Branch**: `010-run` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/010-run/spec.md`

## Summary

Add a run call that boots, advances the video line from Count, and
returns the presented frame. `ultra64 run` writes a PPM. The fixture
program is bytes in the test, with the assembly beside them. Decisions
are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Uses boot, the interpreter, video, and
the MIPS interface.

**Storage**: The command writes one PPM. The library returns pixels in
the caller's buffer.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library and CLI.

**Project Type**: Library plus the `run` subcommand.

**Performance Goals**: The fixture retires a few hundred instructions.
No frame-rate target.

**Constraints**: A missing budget is an error. One Count per retired
instruction. One line per 32 Counts. No wall clock. No window.

**Scale/Scope**: One fixture program and one PPM.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The program uses only instructions and registers earlier waves defined. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The run requires a blank count or an instruction budget. Two calls with the same inputs match. | Pass |
| III. An Unknown Address Is an Error | The fixture touches only mapped addresses. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture image is built in the test. | Pass |
| V. Fixtures Are the Gate | The rectangle and the PPM are pins. Wave 003 still matches. | Pass |
| Product | `ultra64 run` is the command this wave adds. The clock stays the model clock. | Pass |
| Development workflow | Depends on 007, 008, and 009. | Pass |

**Post-design re-check**: Passed. The loop and the PPM are
[contracts/run.md](./contracts/run.md).

## Project Structure

### Documentation (this feature)

```text
specs/010-run/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── run.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── run.zig              # budget, line advance, present at blank
└── cli.zig              # run subcommand, PPM writer
```

**Structure Decision**: `run.zig` calls the interpreter one instruction
at a time and advances the video line from Count. The PPM writer is in
the command, because the library does not open a path.

## Complexity Tracking

No constitution violation.
