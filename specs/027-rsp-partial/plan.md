# Implementation Plan: RSP partial word

**Branch**: `027-rsp-partial` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/027-rsp-partial/spec.md`

## Summary

LWL, LWR, SWL, and SWR retire in `src/rsp.zig`. The address is masked
to 12 bits, the aligned word is read from data memory, and the
big-endian merge from the integer core is applied to that 32-bit word.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The merge is the integer core's 32-bit partial-word merge, copied for this file.

**Storage**: Data memory.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: Two loads and one store. No cycle claim.

**Constraints**: The result is available to the next instruction. The wave 011 misaligned load stays `0x22334455`.

**Scale/Scope**: Four encodings.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The contract names the assembled word and the bytes the store leaves. | Pass |
| II. The Caller Owns the Cartridge and the Budget | A second run assembles the same word. | Pass |
| III. An Unknown Address Is an Error | The address wraps inside data memory. It does not open a new window. | Pass |
| IV. Boot Code Stays Out of the Tree | The bytes are in the test. | Pass |
| V. Fixtures Are the Gate | The assembled word, the uncovered byte, and the wave 011 load are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 011, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rsp.zig    # partial loads and stores
```

**Structure Decision**: The aligned word is read, merged, and written
back in the same retire. A load writes the register. A store writes
only the merged word.
