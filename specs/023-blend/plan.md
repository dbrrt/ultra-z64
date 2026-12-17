# Implementation Plan: Blend

**Branch**: `023-blend` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/023-blend/spec.md`

## Summary

Mode bit 6 makes a one-cycle primitive rectangle blend. Each channel
is the primitive byte plus the expanded memory byte, shifted right by
one. The result is packed back to 16 bits with the alpha bit clear.
With the bit clear, the rectangle stays the wave 020 write.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The 16-bit color image in RDRAM.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One 8 by 8 rectangle. No cycle claim.

**Constraints**: No texel, no coverage wrap, no dither. The wave 020 rectangle still matches.

**Scale/Scope**: One mode bit and one equation inside the primitive rectangle.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The contract names the one equation. Coverage and dither are not invented. | Pass |
| II. The Caller Owns the Cartridge and the Budget | Two runs of the same lists present the same pixels. Count does not advance by itself. | Pass |
| III. An Unknown Address Is an Error | A rectangle that does not fit is refused and writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is words in the test. | Pass |
| V. Fixtures Are the Gate | The triple, the outside pixel, and the wave 020 rectangle are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 020, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # mode bit 6 and the half sum
```

**Structure Decision**: The blend reads the pixel the rectangle was
about to replace, then writes the packed sum. The depth compare still
runs first, so a losing depth writes nothing.
