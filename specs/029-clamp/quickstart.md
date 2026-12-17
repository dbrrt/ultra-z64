# Quickstart: Clamp

```sh
zig build test
```

The three pixels are red, green, green. A mirrored tile writes
nothing. The unclamped row is still red, green, blue, white, then clear.

## Done when

`zig build test` passes.
