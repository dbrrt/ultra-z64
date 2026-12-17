# Quickstart: Texture rectangle

```sh
zig build test
```

The one-cycle row is red, green, blue, white, then clear. A step of
`0x2000` writes nothing. The copy rectangle still shows the four texels.

## Done when

`zig build test` passes.
