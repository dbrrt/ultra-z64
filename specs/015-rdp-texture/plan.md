# Implementation Plan: Textured Triangles

**Branch**: `015-rdp-texture` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/015-rdp-texture/spec.md`

## Summary

When a command list is read, one one-cycle textured triangle writes
nearest 16-bit texels into the color image. Fill and copy rectangles
stay as wave 014 painted them. Decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The edge walk is the in-tree
whole-pixel span walk named in research. No new package.

**Storage**: The color image and the texture image are bytes in main
memory. Texture memory is the 4 KiB array from wave 014. The fixture
is bytes in the test.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host library. No new command.

**Project Type**: Library.

**Performance Goals**: The pinned triangle is 4 pixels. A triangle
past 64 covered pixels is refused. No cycle claim.

**Constraints**: Wave 014 fill and copy pixels stay pinned. A
non-textured triangle still writes no pixel. A refused triangle
writes none of its pixels and stops the run. Count is unchanged by
the list. No C and no GPU rasterizer. If the pin cannot match, the
wave stops and `src/rdp.zig` painting of triangles stays rejected.

**Scale/Scope**: One triangle opcode, RGBA16, one-cycle, no shade, no
depth, no perspective.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Edges, the left-major flag, and nearest texels follow the triangle command. The walk is the subset research names, not a second rasterizer. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The caller supplies the list. Two runs of the same bytes present the same pixels. No wall clock. | Pass |
| III. An Unknown Address Is an Error | A pixel or a texel past memory writes nothing for that command. `0x04900000` stays an error. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is bytes in the test. | Pass |
| V. Fixtures Are the Gate | The presented pixels and the earlier pins are `zig build test`. | Pass |
| Product | The library still links no C and no GPU rasterizer. Painting is ordinary stores. | Pass |
| Development workflow | Depends on 014, which has landed. Later waves do not depend on this one. | Pass |

**Post-design re-check**: Passed. The words and the pixels are
[contracts/triangle.md](./contracts/triangle.md).

## Project Structure

### Documentation (this feature)

```text
specs/015-rdp-texture/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── triangle.md
└── tasks.md
```

### Source Code (repository root)

```text
src/
└── rdp.zig    # paint one textured triangle from the command already traced
```

**Structure Decision**: Wave 014 already loads a 16-bit tile and
presents the color image. This wave adds the triangle walk beside
that painter. The command port and the trace stay as wave 013 left
them.
