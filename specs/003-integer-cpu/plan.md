# Implementation Plan: Integer CPU

**Branch**: `003-integer-cpu` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-integer-cpu/spec.md`

## Summary

Interpret the VR4300 integer instruction set against the wave 002 bus.
The fixture is a byte array in the test, with the assembly written next
to it. No assembler is required. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. 64-by-64 multiply to 128 bits is
schoolbook arithmetic on two 64-bit halves, in this file, because the
wave needs a full HI:LO product.

**Storage**: Registers live on the machine beside RDRAM.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library. No new command.

**Performance Goals**: Correctness only. No cycle budget in this wave.

**Constraints**: Reserved encodings stop. A branch in a delay slot
stops. `CACHE` and `SYNC` retire as no-ops. Register 0 stays zero.
Kernel 64-bit integer mode until wave 004.

**Scale/Scope**: The integer encodings in the contract. No coprocessor
instructions.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Each retired encoding matches the VR4300 integer definition in the contract. Reserved encodings do not run as nearby opcodes. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller sets the program counter and the instruction count. | Pass |
| III. An Unknown Address Is an Error | Loads and stores go through the wave 002 bus. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture bytes are written in the test. | Pass |
| V. Fixtures Are the Gate | Register and memory pin. Earlier tests still pass. | Pass |
| Product | No C. The wide multiply is in-tree and named here. | Pass |
| Development workflow | Depends on 002. | Pass |

**Post-design re-check**: Passed. The encoding list and the divide-by-zero
results are [contracts/integer.md](./contracts/integer.md).

## Project Structure

### Documentation (this feature)

```text
specs/003-integer-cpu/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── integer.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── cpu.zig              # fetch, decode, delay slot, HI/LO, link
```

**Structure Decision**: One interpreter file. Coprocessor 0 and 1 arrive
as later files that `cpu.zig` calls. A reserved coprocessor encoding
stops in this wave.

## Complexity Tracking

The wide multiply is in this repository because the standard library's
overflowing multiply does not return the full 128-bit product. No other
dependency is added.
