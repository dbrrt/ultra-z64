# Quickstart: RSP scalar

## Prerequisites

Wave 010 passes. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The scalar test writes the fixture in
[contracts/rsp.md](./contracts/rsp.md), retires five instructions, and
expects the sum `5` with halted and broke set. It runs a second time.
A taken branch's delay slot is visible. A branch in a delay slot, a
missing opcode, and a vector opcode stop with the destination
unchanged. A wrapping add stores the low 32 bits. A misaligned load
returns the four bytes at that address. An eight-byte transfer round
trip matches, a two-row transfer leaves the skip only in main memory,
and a transfer aimed outside main memory writes nothing. The semaphore
read returns clear and leaves it set. Break with interrupt-on-break
sets RSP interrupt bit 0 without stopping the main processor. Four
retired main-processor instructions retire four scalar instructions.
The wave 003 pin and the wave 010 rectangle still match.

## Done when

`zig build test` passes, and the fixture sum is `5` on both runs.
