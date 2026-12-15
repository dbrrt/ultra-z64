# Implementation Plan: Physical bus

**Branch**: `002-bus` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-bus/spec.md`

## Summary

Add a machine with RDRAM and a read-only cartridge window. kseg0 and
kseg1 mask to a physical address. Every other access is an error that
carries the physical address. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Depends on the cartridge restore from
wave 001.

**Storage**: One RDRAM buffer, 4 or 8 MiB, owned by the machine. The
cartridge bytes stay in the caller's restored image.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library, macOS and Linux.

**Project Type**: Library. No new command.

**Performance Goals**: A load or store is a bounds check and a copy of
at most 8 bytes.

**Constraints**: Sizes other than 4 and 8 MiB are rejected. Unaligned
access writes nothing. Stores to the cartridge window fail. No device
registers in this wave.

**Scale/Scope**: Two mapped physical regions.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | No instructions. The segments match the VR4300 kernel map. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller passes the restored image, the size, and the allocator. | Pass |
| III. An Unknown Address Is an Error | Unmapped physical addresses return an error that includes the address. The pin is `0x04900000`. | Pass |
| IV. Boot Code Stays Out of the Tree | Uses the wave 001 fixture. | Pass |
| V. Fixtures Are the Gate | Word, window, size, and unknown-address tests. Wave 001 tests still pass. | Pass |
| Product | No C. No new dependency. | Pass |
| Development workflow | Depends only on 001. | Pass |

**Post-design re-check**: Passed. The map is [contracts/bus.md](./contracts/bus.md).

## Project Structure

### Documentation (this feature)

```text
specs/002-bus/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── bus.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── cart.zig             # unchanged public header
├── bus.zig              # translate, load, store
└── machine.zig          # rdram buffer + cartridge slice
```

**Structure Decision**: `machine.zig` owns RDRAM. `bus.zig` decodes the
address. Later device waves register their windows in `bus.zig` instead
of answering unknown addresses with zero.

## Complexity Tracking

No constitution violation.
