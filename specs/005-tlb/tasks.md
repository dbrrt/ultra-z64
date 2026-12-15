---
description: "Tasks for the TLB"
---

# Tasks: TLB

**Input**: Design documents from `/specs/005-tlb/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/tlb.md, quickstart.md

**Tests**: Required. `zig build test`. Tests are `test` blocks in `src/cpu.zig`.

**Organization**: Tasks are grouped by user story. kseg0 and kseg1 stay direct maps.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US3`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

```text
src/tlb.zig
src/cpu.zig
src/cop0.zig
src/root.zig
```

## Phase 1: Setup

- [X] T001 Create `src/tlb.zig`, reference it from `src/root.zig`, and store a `Tlb` on `Cpu` in `src/cpu.zig` (`specs/005-tlb/plan.md` Source Code)

## Phase 2: Foundational

- [X] T002 Add `mod`, `tlbl`, and `tlbs` to `src/cop0.zig`, and teach `raise` to accept a vector. Random starts at 31 and decrements once per retired instruction, wrapping to 31 at Wired. A Wired write above 31 stops (`specs/005-tlb/contracts/tlb.md` Global and Random, `data-model.md` `Random`)
- [X] T003 Implement the 32 `data-model.md` `Entry` slots in `src/tlb.zig`: `Entry.mask`, `Entry.vpn`, `Entry.asid`, `Entry.global`, `Entry.even`, and `Entry.odd`. TLBR, TLBWI, TLBWR, and TLBP in `src/cpu.zig`. A page mask outside `contracts/tlb.md` stops the write. Two matches stop the run (depends on T001, T002)

## Phase 3: User Story 1 - Translate a mapped page (Priority: P1)

- [X] T004 [US1] Add a failing test in `src/cpu.zig` that maps virtual page 0 and loads the byte stored through kseg0 (`specs/005-tlb/spec.md` User Story 1)
- [X] T005 [US1] Translate kuseg and kseg2/kseg3 in `src/tlb.zig`, leaving kseg0 and kseg1 direct, so T004 passes (`specs/005-tlb/contracts/tlb.md` Segments) (depends on T003, T004)

## Phase 4: User Story 2 - Miss, invalid, and dirty (Priority: P1)

- [X] T006 [US2] Add failing tests in `src/cpu.zig` for a refill, an invalid page, a clean-page store, and a miss taken while the exception level is set (`specs/005-tlb/spec.md` User Story 2)
- [X] T007 [US2] Raise TLBL, TLBS, and Mod from `src/cpu.zig`. A miss with the exception level clear uses `0x80000000`, or `0x80000080` for a 64-bit address when the matching status bit is set. A miss with the exception level set uses the general vector and keeps EPC. A clean store does not write (`specs/005-tlb/contracts/tlb.md` Exceptions) (depends on T005, T006)

## Phase 5: User Story 3 - Keep user mode out of kernel addresses (Priority: P2)

- [X] T008 [US3] Add failing tests in `src/cpu.zig` for a global hit under another address-space id, a user-mode load of `0x80000000`, and xkphys when the kernel 64-bit bit is set (`specs/005-tlb/spec.md` User Story 3, `data-model.md` `Lookup`)
- [X] T009 [US3] Reject a user-mode kernel address before lookup, honor `Entry.global`, and map xkphys to physical bits 31:0 when Status bit 7 is set and bits 58:32 are zero (`specs/005-tlb/contracts/tlb.md` Segments) (depends on T007, T008)

## Phase 6: Polish

- [X] T010 Confirm the wave 003 exit fixture in `src/cpu.zig` still matches
- [X] T011 Run `zig build test` from `specs/005-tlb/quickstart.md`

## Dependencies & Execution Order

- Setup, then foundational, then US1, US2, and US3 in that order. Polish last.
- No parallel tasks. `src/cpu.zig` and `src/tlb.zig` are one translation path.

## Implementation Strategy

1. Entries and the four TLB instructions
2. A mapped load
3. Miss, invalid, and modification
4. User mode, the global bit, and xkphys
5. The wave 003 fixture
