# Implementation Plan: TLB

**Branch**: `005-tlb` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/005-tlb/spec.md`

## Summary

Add a 32-entry TLB in front of the wave 002 bus for the translated
segments. kseg0 and kseg1 stay direct. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: 32 entries on the machine.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: A lookup scans 32 entries. No faster structure in
this wave.

**Constraints**: Page masks outside the contract stop the TLB write.
Cache attributes are stored and ignored. Unknown physical addresses
still error after translation.

**Scale/Scope**: 32 entries, the page sizes in the contract.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Refill, invalid, and modification match the VR4300 TLB chapter. | Pass |
| II. The Caller Owns the Cartridge and the Budget | No new caller input. The program writes the entries. | Pass |
| III. An Unknown Address Is an Error | A successful translation that lands on an unmapped physical address is still the wave 002 error. | Pass |
| IV. Boot Code Stays Out of the Tree | Handlers are test bytes. | Pass |
| V. Fixtures Are the Gate | Hit, miss, dirty, and user-mode pins. Wave 003 still matches. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 004. Does not require 006. | Pass |

**Post-design re-check**: Passed. The entry layout is
[contracts/tlb.md](./contracts/tlb.md).

## Project Structure

### Documentation (this feature)

```text
specs/005-tlb/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── tlb.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── tlb.zig              # 32 entries, probe, refill, xkphys
```

**Structure Decision**: `bus.zig` asks `tlb.zig` to translate when the
segment is not direct. Devices stay in the physical map.

## Complexity Tracking

No constitution violation.
