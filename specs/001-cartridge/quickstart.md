# Quickstart: Cartridge image

## Prerequisites

Zig 0.16.0. No network. No cartridge dump.

## Validate

```sh
zig build test
```

The cart tests restore the three layouts from
[contracts/header.md](./contracts/header.md) and compare every field.
One test runs `ultra64 header` against a temporary file and compares
the printed text. A 63-byte image fails.

```sh
zig build
```

This installs `zig-out/bin/ultra64`. `ultra64 --version` prints
`ultra64 0.0.0`.

## Done when

`zig build test` passes, and a 63-byte image produces no title.
