# Quickstart: Integer CPU

## Prerequisites

Waves 001 and 002 pass. Zig 0.16.0. No assembler and no cartridge dump.

## Validate

```sh
zig build test
```

The integer test writes the fixture program into RDRAM, runs the pinned
count, and compares the registers and the word at physical `0x1000`.
A separate test stops on a reserved encoding with the destination
unchanged.

## Done when

`zig build test` passes, including the wave 001 and 002 tests.
