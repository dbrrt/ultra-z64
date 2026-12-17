# Contract: Window

## Shown pixels

The wave 010 rectangle is 8 by 8. The scale is 80. The window is 640
by 640.

| Window pixel | Source | Channels |
|--------------|--------|----------|
| `(0, 0)` | `(0, 0)` | red `(255, 0, 0)` |
| `(79, 0)` | `(0, 0)` | red `(255, 0, 0)` |
| `(0, 80)` | `(0, 1)` | green `(0, 255, 0)` |

The test reads those pixels and does not open a window.

## Refusal

| Condition | Result |
|-----------|--------|
| Width or height is 0 | No window |
| System is not macOS | `ultra64: cannot open a window`, no AppKit link |
| Library build | No window import and no AppKit link |
