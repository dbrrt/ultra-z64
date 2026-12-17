# Implementation Plan: RSP task

**Branch**: `022-rsp-task` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/022-rsp-task/spec.md`

## Summary

The main processor writes the wave 011 scalar program into instruction
memory, writes 2 and 3 into data memory, clears halt with
interrupt-on-break, and polls status until break. The stored word is
5 and the RSP interrupt bit is set. No display list runs.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: RSP data memory and instruction memory.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: Five RSP instructions. No cycle claim beyond the existing lockstep.

**Constraints**: The main processor must not stop. The vector sum still matches. No display list.

**Scale/Scope**: One CPU program and the status bits that start and finish it.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Break halts, sets broke, and raises the RSP interrupt when interrupt-on-break is set. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The test supplies the instruction budget. Two runs store 5. | Pass |
| III. An Unknown Address Is an Error | `0x04900000` stays an error. The program uses the RSP windows from wave 011. | Pass |
| IV. Boot Code Stays Out of the Tree | The program is words in the test. | Pass |
| V. Fixtures Are the Gate | The sum, the interrupt, and the vector pin are `zig build test`. | Pass |
| Product | No C. The RSP instruction set runs. No microcode shortcut. | Pass |
| Development workflow | Depends on 012 and 019, which have landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/cpu.zig    # the main processor writes, starts, and waits
src/rsp.zig    # already retires one scalar instruction per main step
```

**Structure Decision**: The lockstep from wave 011 already retires one
RSP instruction for each retired main instruction while halt is clear.
This wave pins that path with the scalar add, started by a store to
the status register.
