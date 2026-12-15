# Quickstart: Run

## Prerequisites

Waves 007, 008, and 009 pass. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The run test builds the fixture, runs one blank, and compares the 8 by
8 frame to [contracts/run.md](./contracts/run.md). It runs a second time
and compares again. A call with no budget retires nothing. The command
test writes a PPM to a temporary file and compares the header and the
first pixel. The wave 003 fixture still matches.

```sh
zig build
zig-out/bin/ultra64 --version
```

## Done when

`zig build test` passes, and the same fixture presents the same
rectangle twice.
