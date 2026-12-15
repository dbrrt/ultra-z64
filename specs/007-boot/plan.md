# Implementation Plan: Boot

**Branch**: `007-boot` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/007-boot/spec.md`

## Summary

Place a cartridge into a reset machine by copying the game and writing
the post-boot registers. The caller names the chip. No boot bytes are
executed or checked in. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Uses the cartridge image, the machine,
and coprocessor 0.

**Storage**: Writes RDRAM and coprocessor 0. Does not allocate a second
cartridge buffer.

**Testing**: `zig build test`. The fixture image is built in the test.
See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library. No new command. `ultra64 run` is wave 010.

**Performance Goals**: The copy is at most 1 MiB.

**Constraints**: Identities outside the contract fail before the copy.
Images shorter than `0x1000` fail. No PIF ROM.

**Scale/Scope**: One cold boot. No warm reset.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The entry adjustments match the CIC table on n64brew. The registers are the post-boot state, not a simulated boot ROM. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller passes bytes, chip, video standard, and memory size. | Pass |
| III. An Unknown Address Is an Error | Boot writes RDRAM and coprocessor 0 only. | Pass |
| IV. Boot Code Stays Out of the Tree | No PIF ROM, no IPL3 binary, no commercial image. | Pass |
| V. Fixtures Are the Gate | Register and boot-info pins. | Pass |
| Product | High-level boot is the product's boot. | Pass |
| Development workflow | Depends on 001, 002, and 004. | Pass |

**Post-design re-check**: Passed. The register table is
[contracts/boot.md](./contracts/boot.md).

## Project Structure

### Documentation (this feature)

```text
specs/007-boot/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── boot.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── boot.zig             # identity, copy, boot-info, register state
```

**Structure Decision**: `boot.zig` fills a machine that waves 002 and
004 already know how to run. It does not fetch from a boot vector.

## Complexity Tracking

No constitution violation. Skipping the boot ROM is the constitution,
not a shortcut around it.
