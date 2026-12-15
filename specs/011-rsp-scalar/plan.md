# Implementation Plan: RSP Scalar

**Branch**: `011-rsp-scalar` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/011-rsp-scalar/spec.md`

## Summary

Add the RSP's 4 KiB data memory, 4 KiB instruction memory, scalar
registers, and the scalar instruction set. The main processor reaches
them on the physical map. A transfer finishes inside the length write.
Each retired main-processor instruction retires one scalar instruction
while the RSP is not halted. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The scalar unit is an interpreter in
this repository. No assembler and no third-party emulator.

**Storage**: DMEM and IMEM live on the machine beside RDRAM. The
fixture is words in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The fixture retires five scalar instructions.
No cycle-accurate claim.

**Constraints**: Vector encodings stop. Missing opcodes stop. Add and
subtract wrap. A transfer outside RDRAM writes nothing. Count still
advances only for the main processor. The RSP starts halted.

**Scale/Scope**: The scalar encodings in the contract, the eight
registers at `0x04040000`, and `SP_PC` at `0x04080000`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Scalar opcodes follow the RSP CPU-core page. Registers and DMA follow the RSP interface page. Vector encodings are not executed as nearby scalar opcodes. | Pass |
| II. The Caller Owns the Cartridge and the Budget | A scalar run takes an instruction count. The same bytes and the same count match. No wall clock. | Pass |
| III. An Unknown Address Is an Error | Only the two 4 KiB banks and the named registers are new. `0x04900000` stays an error. A bad transfer writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is words in the test. Boot does not clear halt. | Pass |
| V. Fixtures Are the Gate | The sum, the delay slot, the transfer, and the earlier pins are checked by `zig build test`. | Pass |
| Product | No C, no microcode interpreter, no GPU. The library still does not open a path. | Pass |
| Development workflow | Depends on 010, which has landed. Wave 012 owns the vector unit. | Pass |

**Post-design re-check**: Passed. The encodings and the register map are
[contracts/rsp.md](./contracts/rsp.md).

## Project Structure

### Documentation (this feature)

```text
specs/011-rsp-scalar/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── rsp.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── rsp.zig       # DMEM, IMEM, scalar interpreter, DMA, registers
├── machine.zig   # claim the new physical windows
├── cpu.zig       # one scalar step after each retired instruction
├── mi.zig        # SP pending bit
└── root.zig      # export the RSP
```

**Structure Decision**: `rsp.zig` does not import the machine. The
machine owns the struct and passes RDRAM and the interrupt register
in. The main-processor interpreter calls one scalar step only after
an instruction retires, and only when the RSP is not halted, so a
halted RSP leaves every earlier fixture on the same path as before.
