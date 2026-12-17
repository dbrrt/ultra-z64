# Quickstart: RSP partial word

```sh
zig build test
```

LWL and LWR assemble `0x11223344`. SWL leaves the byte `0x01` and the
following byte `0x55`. The wave 011 misaligned load still reads
`0x22334455`.

## Done when

`zig build test` passes.
