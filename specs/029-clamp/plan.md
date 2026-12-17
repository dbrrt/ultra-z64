# Implementation Plan: Clamp

**Branch**: `029-clamp` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/029-clamp/spec.md`

## Summary

Set Tile Size stores the inclusive 10.2 range on the tile. A texture
rectangle may sample a tile whose clamp bits are set, mask and shift
are 0, and mirror is clear. A coordinate outside that range becomes
the nearer edge. Mirror, a nonzero mask, or a nonzero shift is refused
before a write.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The tile's size fields and texture memory.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: Three pixels. No cycle claim.

**Constraints**: The load still requires a tile without clamp. Triangles stay unclamped. The wave 028 row stays.

**Scale/Scope**: One command and the clamp check in the rectangle sampler.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The edge is the tile size. Mirror and a nonzero mask write nothing. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The three pixels are the same on a second run. | Pass |
| III. An Unknown Address Is an Error | A sample that does not fit is refused and writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The list is words in the test. | Pass |
| V. Fixtures Are the Gate | The repeated green pixel, the mirror refusal, and the wave 028 row are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 028, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # tile size and clamp
```

**Structure Decision**: The block load still sees the plain tile. A
later Set Tile turns clamp on, and Set Tile Size names the edge. The
sampler clamps only then.
