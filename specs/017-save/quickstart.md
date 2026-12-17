# Quickstart: Cartridge save

## Prerequisites

Wave 008 passes. Zig 0.16.0. No cartridge dump and no save file.

## Validate

```sh
zig build test
```

The save test writes one byte of EEPROM, one byte of SRAM, and one
byte of Flash, as [contracts/save.md](./contracts/save.md) pins them.
Kind `0x04` changes nothing. The wave 014 fill, the wave 003 pin, and
physical `0x04900000` still match.

## Done when

`zig build test` passes, and each of the three kinds reads its byte
back.
