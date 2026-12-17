# Implementation Plan: RSP likely branch

**Branch**: `026-rsp-likely` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/026-rsp-likely/spec.md`

## Summary

BEQL, BNEL, BLEZL, BGTZL, BLTZL, BGEZL, BLTZALL, and BGEZALL retire in
`src/rsp.zig`. An untaken one records the slot and then skips it. A
branch that actually executes in a slot still stops the run.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The pending delay slot on the RSP.

**Testing**: `zig build test`.

**Target Platform**: Host library.

**Project Type**: Library.

**Performance Goals**: The pinned branches. No cycle claim.

**Constraints**: A branch in a slot that runs still stops. The wave 011 slot still writes 7.

**Scale/Scope**: Eight branch encodings and a nullify bit on the delay slot.

## Constitution Check

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The Manual Is the Instruction | Taken runs the slot. Untaken skips it. The link is written either way. | Pass |
| II. The Caller Owns the Cartridge and the Budget | A skipped slot consumes one retired instruction and changes no register. | Pass |
| III. An Unknown Address Is an Error | These encodings do not add a memory window. | Pass |
| IV. Boot Code Stays Out of the Tree | The words are in the test. | Pass |
| V. Fixtures Are the Gate | The taken slot, the skipped slot, and the link are `zig build test`. | Pass |
| Product | No C. | Pass |
| Development workflow | Depends on 011, which has landed. | Pass |

**Post-design re-check**: Passed.

## Project Structure

```text
src/rsp.zig    # nullify bit on the delay slot
```

**Structure Decision**: The branch records whether the slot is
nullified. The next retire either executes the slot or sets the
program counter to the fall-through.
