---
description: "Tasks for high-level boot"
---

# Tasks: Boot

**Input**: Design documents from `/specs/007-boot/`

**Tests**: `zig build test`, in `src/boot.zig`.

## Phase 1: Setup

- [X] T001 Create `src/boot.zig` and export it from `src/root.zig` (`specs/007-boot/plan.md`)

## Phase 2: Foundational

- [X] T002 Reject an image shorter than `0x1000` and an identity outside the contract before RDRAM is written (`data-model.md` `Request.image`, `Request.identity`)

## Phase 3: User Story 1 - Boot a homebrew cartridge (Priority: P1)

- [X] T003 [US1] Pin the homebrew fixture: PC `0x80000400`, the word at physical `0x400`, the seven boot-info words, and r29, r19–r23 (`specs/007-boot/contracts/boot.md` Fixture)
- [X] T004 [US1] Copy from offset `0x1000` to the physical entry, at most 1 MiB and not past RDRAM, and write boot info at `0x300` (depends on T002, T003)

## Phase 4: User Story 2 - Apply the chip's entry adjustment (Priority: P1)

- [X] T005 [US2] Pin 6103, 6106, 7102, and 6105 program counters and seeds
- [X] T006 [US2] Apply the 32-bit entry adjustment from `contracts/boot.md` Identities. Set Status `0x34000000`, Config `0x7006E463`, and zero Count, Compare, and Cause (`data-model.md` `Machine after boot.pc`) (depends on T004, T005)

## Phase 5: Polish

- [X] T007 `zig build test` passes, including earlier pins

## Dependencies

The identity check blocks the copy. The homebrew pin lands before the chip adjustments.
