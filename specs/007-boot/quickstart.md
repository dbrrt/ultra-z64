# Quickstart: Boot

## Prerequisites

Waves 001, 002, and 004 pass. Zig 0.16.0. No cartridge dump.

## Validate

```sh
zig build test
```

The boot test builds the fixture in memory, boots it as homebrew, and
compares the program counter, the copied word, the boot-info words, and
the five boot registers to [contracts/boot.md](./contracts/boot.md).
Separate cases check the 6103 and 6106 adjustments and a PAL override.

## Done when

`zig build test` passes, and the tree still has no boot ROM.
