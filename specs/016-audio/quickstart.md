# Quickstart: Audio samples

## Prerequisites

Wave 008 passes. Zig 0.16.0. No cartridge dump and no audio device.

## Validate

```sh
zig build test
```

The audio test copies the 128 bytes from
[contracts/audio.md](./contracts/audio.md). A disabled length write
changes nothing. A length past memory stops the run and writes nothing.
The wave 014 fill, the wave 003 pin, and physical `0x04900000` still
match.

## Done when

`zig build test` passes, and the caller buffer is the 128 fixture bytes
with the audio interrupt bit set.
