# Implementation Plan: Texture rectangle

**Branch**: `028-tex-rect` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/028-tex-rect/spec.md`

## Summary

One-cycle mode already paints a primitive rectangle. Opcodes `0x24`
and `0x25` in that mode use the copy rectangle's sampler. The texel
replaces the pixel. A step other than `0x1000` by `0x0400` is refused
before any write.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The 16-bit color image and the 4 KiB texture memory.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: One row of four texels. No cycle claim.

**Constraints**: No perspective, no other step, no triangle change. The copy rectangle stays.

**Scale/Scope**: The one-cycle path of two opcodes that copy mode already samples.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | The step and the replacement are named. A different step writes nothing. | Pass |
| II. The Caller Owns the Cartridge and the Budget | Two runs present the same row. Count does not advance by itself. | Pass |
| III. An Unknown Address Is an Error | A rectangle that does not fit is refused and writes nothing. | Pass |
| IV. Boot Code Stays Out of the Tree | The list is words in the test. | Pass |
| V. Fixtures Are the Gate | The four texels, the outside pixel, and the copy rectangle are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 014, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rdp.zig    # one-cycle opcodes 0x24 and 0x25
```

**Structure Decision**: The copy sampler already refuses the wrong
step and writes the texel. One-cycle mode calls it for those two
opcodes and keeps the primitive rectangle for opcode `0x36`.
