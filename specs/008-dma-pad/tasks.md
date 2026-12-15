---
description: "Tasks for PI DMA and controllers"
---

# Tasks: DMA and controllers

**Input**: Design documents from `/specs/008-dma-pad/`

**Tests**: `zig build test`, in `src/pi.zig` and `src/si.zig`.

## Phase 1: Setup

- [X] T001 Create `src/pi.zig` and `src/si.zig` and hang them on `Machine` (`specs/008-dma-pad/plan.md`)

## Phase 2: User Story 1 - Copy from the cartridge (Priority: P1)

- [X] T002 [US1] Pin a 32-byte copy from `0x10000000` and an error on DRAM `0x1004` (`specs/008-dma-pad/contracts/pi-si.md` Fixture)
- [X] T003 [US1] Write-length copies into RDRAM. The length is the low 24 bits plus one. DRAM is 8-byte aligned and the cartridge address is 2-byte aligned. A bad range or a read-length into ROM sets the error bit and copies nothing (depends on T001, T002)

## Phase 3: User Story 2 - Read a controller (Priority: P1)

- [X] T004 [US2] Pin buttons `0x8000`, stick `20` and `-10`, as `80 00 14 F6`, and bit 7 on an absent port
- [X] T005 [US2] SI copies 64 bytes. PIF ROM reads are zero. Byte 63 equal to `0x01` runs joybus and then reads back as zero. Port 1 is present by default (`data-model.md` ports) (depends on T003, T004)

## Phase 4: Polish

- [X] T006 Domain-1 timing registers take header bytes 3, 2, and 1. `0x04900000` still errors. `zig build test` passes

## Dependencies

PI copy before joybus. No parallel tasks.
