# Quickstart: Window

## Prerequisites

Wave 010 passes. Zig 0.16.0. The test does not open a window.

## Validate

```sh
zig build test
```

The window test samples the rectangle at the scale in
[contracts/window.md](./contracts/window.md). An empty frame opens
nothing.

## Done when

`zig build test` passes, the corner pixel is red, and no window was
opened.
