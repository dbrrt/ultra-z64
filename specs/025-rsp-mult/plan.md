# Implementation Plan: RSP multiply

**Branch**: `025-rsp-mult` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/025-rsp-mult/spec.md`

## Summary

MULT, MULTU, DIV, DIVU, and the four moves between a scalar register
and HI or LO retire in `src/rsp.zig`. A shift with a nonzero rs field
uses the shift amount and ignores rs. Division by zero uses the same
32-bit table as the integer core, without the 64-bit sign extension.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The 64-bit product is a host multiply of two 32-bit values.

**Storage**: HI and LO on the RSP.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: The pinned words. No cycle claim.

**Constraints**: No vector change. The wave 011 sum stays 5. Division by zero does not stop.

**Scale/Scope**: Eight scalar encodings and three shift encodings that used to stop.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The contract names the product, the quotient, and the division-by-zero table. | Pass |
| II. The Caller Owns the Cartridge and the Budget | Two runs of the same words write the same HI and LO. | Pass |
| III. An Unknown Address Is an Error | These encodings touch registers only. | Pass |
| IV. Boot Code Stays Out of the Tree | The words are in the test. | Pass |
| V. Fixtures Are the Gate | The product, the quotient, the shift, and the wave 011 sum are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 011, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rsp.zig    # HI, LO, and the shift encodings
```

**Structure Decision**: The product is computed when the multiply
retires. MFLO and MFHI read it later. A destination of register 0
discards the move and leaves HI and LO unchanged.
