# Implementation Plan: Exceptions

**Branch**: `004-exceptions` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/004-exceptions/spec.md`

## Summary

Add coprocessor 0 and turn the wave 003 stops, except a branch in a
delay slot, into the exceptions the manual names. Count advances once
per retired instruction. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: Coprocessor 0 registers on the machine.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library.

**Project Type**: Library. No new command.

**Performance Goals**: Exception entry is a register write and a program
counter update. No timing target.

**Constraints**: PRId is `0x00000B22` and ignores writes. Bus error,
cache error, watchpoint, and reset are not raised. A branch in a delay
slot still stops. TLB exceptions wait for wave 005.

**Scale/Scope**: The registers and codes in the contract.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Vectors, codes, and ERET follow the VR4300 exception chapter. Reserved encodings enter the reserved-instruction handler. | Pass |
| II. The Caller Owns the Cartridge and the Budget | Count advances only when an instruction retires. No wall clock. | Pass |
| III. An Unknown Address Is an Error | The bus still errors. The CPU turns an alignment or kernel-address failure into an address error. A true unknown address stays an error from the bus and stops, because no exception code means "unmapped device". | Pass |
| IV. Boot Code Stays Out of the Tree | Fixtures are bytes in the test. | Pass |
| V. Fixtures Are the Gate | Syscall, overflow, and timer pins. Wave 003 still matches. | Pass |
| Product | Model clock is one Count per instruction, as the constitution says. | Pass |
| Development workflow | Depends on 003. | Pass |

**Post-design re-check**: Passed. Registers and codes are
[contracts/cop0.md](./contracts/cop0.md).

## Project Structure

### Documentation (this feature)

```text
specs/004-exceptions/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── cop0.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── cop0.zig             # registers, exception entry, ERET, Count
└── cpu.zig              # stops become cop0 entries
```

**Structure Decision**: Exception entry lives in `cop0.zig`. The
interpreter asks it to raise a code instead of returning a stop. An
unknown physical address is still a bus error and stops, so principle
III stays a hard error rather than a bus-error exception this wave does
not raise.

## Complexity Tracking

No constitution violation.
