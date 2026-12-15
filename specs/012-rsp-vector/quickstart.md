# Quickstart: RSP Vector

## Prerequisites

Waves 001 through 011 pass. Zig 0.16.0. No assembler.

## Validate

```sh
zig build test
```

The vector test writes the fixture into instruction memory and data
memory, runs the pinned count, and compares the stored sum. A second
test checks the fractional multiply. The wave 011 scalar fixture and
the wave 010 rectangle still run in the same command.

## Done when

`zig build test` passes, including the earlier waves.
