# Quickstart: Physical bus

## Prerequisites

Wave 001 tests already pass. Zig 0.16.0.

## Validate

```sh
zig build test
```

The bus tests store `0x01020304` at physical 0 and read the bytes
`01 02 03 04`. They load the wave 001 fixture through `0xB0000000`.
They reject physical `0x04900000` and a store into the cartridge
window. The 4 MiB and 8 MiB sizes disagree at physical `0x400000`.

## Done when

`zig build test` passes, including every wave 001 test.
