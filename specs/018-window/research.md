# Research: Window

## Decision: Sample the same scale the window uses

**Rationale**: The exit test is the rectangle's pixels, and `zig build
test` must not open a window. One scale function feeds the sampler and
the bitmap. An 8-pixel frame uses scale 80, so the window is 640 by
640. Source row 1 begins at window y 80.

**Alternatives considered**: Opening AppKit from the test would block
until a person closed the window. A fixed 320-pixel window would drop
the scale the presenter already uses.

## Decision: Refuse before any presenter call

**Rationale**: A width or height of 0 returns empty and does not import
a presenter. A non-macOS build returns unsupported and the command
prints `ultra64: cannot open a window`. The library module is not
passed to the AppKit link.

**Alternatives considered**: A second window system would amend the
product rule. Linking AppKit into the library would break it.
