# Implementation Plan: DMA and controllers

**Branch**: `008-dma-pad` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/008-dma-pad/spec.md`

## Summary

Map the PI and SI registers, copy aligned blocks, and answer joybus
commands from the caller's four port samples. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: 64 bytes of PIF RAM on the machine. Port samples live on
the machine and the caller replaces them.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: A copy is a bounded memcpy of the requested
length, rejected when it would leave the source or the destination.

**Constraints**: Alignments outside the contract error. Pak commands
error. No CPU interrupt yet. ROM bytes are not modified.

**Scale/Scope**: PI DMA, SI DMA, four ports.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Directions and the length-minus-one rule match the n64brew PI page. Button bits match the published pad map. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The sample is an argument, not a device poll. | Pass |
| III. An Unknown Address Is an Error | Only the registers and PIF windows this wave names become readable. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | PIF ROM reads return zero because the region is locked, and the bytes are not in the tree. | Pass |
| V. Fixtures Are the Gate | A 32-byte copy and one pad read. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 002 and 003. | Pass |

**Post-design re-check**: Passed. Registers and joybus bytes are
[contracts/pi-si.md](./contracts/pi-si.md).

## Project Structure

### Documentation (this feature)

```text
specs/008-dma-pad/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── pi-si.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── pi.zig               # DMA and domain-1 timing
└── si.zig               # PIF RAM, 64-byte DMA, joybus
```

**Structure Decision**: The bus gains two physical windows. Finish bits
are readable here. Wave 009 is what raises the CPU interrupt from those
bits.

## Complexity Tracking

No constitution violation. Rejecting misaligned DMA is the scheduled
boundary. The hardware quirk stays unscheduled rather than half
implemented.
