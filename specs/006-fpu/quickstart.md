# Quickstart: Floating-point unit

## Prerequisites

Wave 004 passes. Zig 0.16.0.

## Validate

```sh
zig build test
```

The FPU tests compare the double add and divide to the bit patterns in
[contracts/fpu.md](./contracts/fpu.md), take a true branch and a false
likely branch, and raise unimplemented on a denormal. The wave 003
fixture still matches.

## Done when

`zig build test` passes, including the earlier pins.
