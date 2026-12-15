# Quickstart: DMA and controllers

## Prerequisites

Waves 002 and 003 pass. Zig 0.16.0.

## Validate

```sh
zig build test
```

The DMA test copies 32 bytes and rejects a misaligned address. The pad
test processes one joybus block and checks the A bit, the stick bytes,
and the empty port. Physical `0x04900000` still errors.

## Done when

`zig build test` passes, including the earlier pins.
