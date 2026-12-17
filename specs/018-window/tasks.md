---
description: "Tasks for the macOS window pin of the wave 010 rectangle"
---

# Tasks: Window

**Input**: Design documents from `/specs/018-window/`

**Tests**: `zig build test`, in `src/cli.zig`. The test does not open a window.

## Phase 1: Setup

- [X] T001 Share one scale between the sampler and the bitmap in `src/window.zig` (`data-model.md` Shown.scale, Shown.width, Shown.height, Shown.pixel)

## Phase 2: Foundational

- [X] T002 Keep the macOS presenter in `src/window_mac.zig` on that bitmap, and keep the library free of the import (`data-model.md` Refusal.line)

## Phase 3: User Story 1 - Show the rectangle (Priority: P1)

- [X] T003 [US1] Pin the 640 by 640 rectangle, red at `(0, 0)` and green at `(0, 80)`, and an empty frame that opens nothing (`specs/018-window/contracts/window.md` Shown pixels)
- [X] T004 [US1] Sample those pixels from `src/cli.zig` without opening a window (`data-model.md` Shown.pixel, Refusal.empty) (depends on T001, T003)

## Phase 4: User Story 2 - Refuse a window off macOS (Priority: P1)

- [X] T005 [US2] Pin the line `cannot open a window` (`specs/018-window/contracts/window.md` Refusal)
- [X] T006 [US2] Return that refusal from `src/window.zig` before a presenter call, and print it from `src/cli.zig` (`data-model.md` Refusal.line) (depends on T002, T005)

## Phase 5: Polish

- [X] T007 The wave 010 rectangle still matches. `zig build test` passes and opens no window

## Dependencies

The scale exists before the pin. The refusal is the same function the
sampler lives beside. No parallel tasks.

## Parallel example

None. `src/window.zig` is on the critical path.

## Implementation strategy

The sampled rectangle is the MVP. The empty frame and the non-macOS
line follow it. The library stays free of AppKit.
