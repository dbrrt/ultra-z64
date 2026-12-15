# Quickstart: TLB

## Prerequisites

Waves 001 through 004 pass. Zig 0.16.0.

## Validate

```sh
zig build test
```

The TLB tests cover a hit, a refill, an invalid page, a clean-page
store, a global entry, and a user-mode kernel load. The wave 003
fixture still matches.

## Done when

`zig build test` passes, including the earlier pins.
