# Implementation Plan: Cartridge image

**Branch**: `001-cartridge` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-cartridge/spec.md`

## Summary

Ship the `ultra64` module and the `ultra64 header` command. The caller
passes cartridge bytes. The first word selects a byte order, the image
is restored to big-endian, and the 64-byte header is decoded. Decisions
are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Byte swapping uses the standard library.

**Storage**: The caller's buffer. The command reads one file into that
buffer. The library does not open a path.

**Testing**: `zig build test`. Tests are `test` blocks in `src/`. See
[quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux.

**Project Type**: Library plus a CLI. The library is the module
`ultra64`. The command is `ultra64`.

**Performance Goals**: A 64 MiB image is restored with one pass over the
bytes. No throughput target beyond that.

**Constraints**: No C. No network. Default size limit 64 MiB. Images
shorter than 64 bytes, odd pair-swapped images, and misaligned
word-swapped images are errors. Version string `0.0.0`.

**Scale/Scope**: One header. No CPU, no bus, no boot.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | No instructions execute in this wave. | Pass |
| II. The Caller Owns the Cartridge and the Budget | The library takes bytes, a limit, and an allocator. The command is the only path opener. | Pass |
| III. An Unknown Address Is an Error | No address map yet. | Pass |
| IV. Boot Code Stays Out of the Tree | The fixture is 64 bytes this repository writes. It is not a commercial image and not a boot ROM. | Pass |
| V. Fixtures Are the Gate | `zig build test` compares fields and the command text to pins. | Pass |
| Product | Zig 0.16.0, module `ultra64`, no C, no third-party dependency. | Pass |
| Development workflow | First wave. Nothing to implement before it. | Pass |

**Post-design re-check**: Passed. The field offsets and the command text
are [contracts/header.md](./contracts/header.md).

## Project Structure

### Documentation (this feature)

```text
specs/001-cartridge/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── header.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
build.zig
build.zig.zon            # version 0.0.0, zig 0.16.0, no dependencies
src/
├── root.zig             # module entry
├── cart.zig             # restore byte order, decode the header
└── cli.zig              # argv, header command, process exit
```

**Structure Decision**: One library module and one executable. Tests live
in `src/cart.zig` and `src/cli.zig`. There is no `tests/` tree. Later
waves add files beside these and do not replace this layout.

## Complexity Tracking

No constitution violation. The command exists because the library is
forbidden to open a path, and a person still needs to point at a file.
