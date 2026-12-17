# Quickstart: RSP likely branch

```sh
zig build test
```

A taken slot writes 7. An untaken slot whose instruction is a branch
does not stop the run, and the next instruction writes 9. An untaken
BLTZALL leaves the link at 8.

## Done when

`zig build test` passes.
