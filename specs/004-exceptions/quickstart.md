# Quickstart: Exceptions

## Prerequisites

Waves 001 through 003 pass. Zig 0.16.0.

## Validate

```sh
zig build test
```

One test takes a system call and returns. One test overflows an add.
One test arms Compare and expects a single timer interrupt, then repeats
it with the master enable clear. The wave 003 fixture is unchanged.

## Done when

`zig build test` passes, including the earlier pins.
