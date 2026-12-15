# Implementation Plan: RDP Commands

**Branch**: `013-rdp-commands` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/013-rdp-commands/spec.md`

## Summary

Decode an RDP command list into a trace when the end register is
written. The list may come from RDRAM or DMEM. Nothing is drawn.
Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The trace is a list grown with the
caller's allocator.

**Storage**: Command words live on the machine beside RDRAM. The
fixture is bytes in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The fixture is three commands. No cycle claim.

**Constraints**: A short or out-of-range list adds nothing and stops
the run. A rectangle or triangle writes no pixel. Count is unchanged
by the trace itself. The activity counters stay zero.

**Scale/Scope**: The command opcodes in the contract, the command port
at `0x04100000`, and the four span-test words at `0x04200000`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Command length and register behavior follow the RDP commands and interface pages. A triangle is not treated as a one-word opcode. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller supplies the list. Two calls with the same bytes match. No wall clock. | Pass |
| III. An Unknown Address Is an Error | The new windows are the ones the interface page names. `0x04900000` stays an error. A bad list writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is bytes in the test. | Pass |
| V. Fixtures Are the Gate | The trace, the untouched sentinel, and the earlier pins are `zig build test`. | Pass |
| Product | No C and no GPU rasterizer. | Pass |
| Development workflow | Depends on 011, which has landed. Wave 014 paints rectangles. | Pass |

**Post-design re-check**: Passed. The opcodes and the port are
[contracts/rdp.md](./contracts/rdp.md).

## Project Structure

### Documentation (this feature)

```text
specs/013-rdp-commands/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── rdp.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
├── rdp.zig       # command port, trace, span-test words
├── machine.zig   # claim the new windows
├── rsp.zig       # COP0 c8–c15 are this port
├── cpu.zig       # point the scalar unit at the port while it runs
├── mi.zig        # clear the display interrupt from the mode write
└── root.zig
```

**Structure Decision**: `rdp.zig` does not import the machine. The
machine passes RDRAM, data memory, and the interrupt register in.
The scalar unit reaches the same port through its control-register
moves while the main interpreter is running.
