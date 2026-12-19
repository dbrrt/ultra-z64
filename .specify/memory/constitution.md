<!--
Sync Impact Report
- Version change: 1.1.0 → 1.2.0
- Modified principles: none
- Added sections: none
- Removed sections: none
- Product rule expanded: the command on Linux may link libc and load GTK 4 and ALSA at run time to show a presented frame. The library still links no window framework.
- Follow-up TODOs: none
-->

# ultra-z64 Constitution

## Core Principles

### I. The Manual Is the Instruction

An instruction or register this project implements does what the VR4300
user's manual defines, and a device register does what the matching
n64brew page defines. A reserved instruction encoding raises a
reserved-instruction exception once exceptions exist. Before that wave,
the run stops, and the destination register is unchanged. The core MUST
NOT execute a reserved encoding as a nearby opcode. A delay slot runs
before the branch target, and a likely branch that is not taken skips
the delay slot.

### II. The Caller Owns the Cartridge and the Budget

The caller provides the cartridge bytes, the save bytes, the controller
sample, the allocator, the video standard, the memory size, and the run
budget. The library MUST NOT open a path, contact the network, start a
thread, or read the wall clock. The budget is a count of retired
instructions or of vertical blanks. The same bytes, the same sample, and
the same budget produce the same registers, the same memory, and the
same presented frame.

### III. An Unknown Address Is an Error

A load or store to an address the current map does not implement is an
error that names the address, and it writes nothing. The core MUST NOT
answer that access with zero and continue. A later wave that implements
the address removes the error for the addresses it names. A fixture that
pins an error uses an address no scheduled wave maps.

### IV. Boot Code Stays Out of the Tree

The repository MUST NOT contain the PIF ROM, IPL2, a Nintendo IPL3, CIC
firmware, or a commercial game. The default boot is the high-level
sequence the boot wave names. It copies the game and sets the state that
sequence leaves. It does not execute boot bytes. A caller may pass a PIF
image for one run. The library does not embed one. Fixtures are images
this repository builds from its own bytes.

### V. Fixtures Are the Gate

`zig build test` MUST pass with no network and without launching another
emulator. Fixtures and their expected registers, memory, and frames live
in the repository. A script that regenerates expected output is not the
gate. Each wave has one exit outcome, and that outcome is checked
against those fixtures. A pin from an earlier wave still matches after a
later wave lands.

## Product

ultra-z64 is a Nintendo 64 player: a library and a command named `ultra-z64`.
The language is Zig. The compiler is 0.16.0, pinned in `build.zig.zon`
when the package is created. The library MUST NOT compile or link C
code, libc, or another emulator. Dynarec, a microcode interpreter that
skips the RSP, and a GPU rasterizer are out of this version.

The modeled CPU is a big-endian VR4300, PRId `0x00000B22`. The clock
inside a run is the Count register. Through the run wave, one retired
instruction advances Count by one. That rate is the model. It is not a
claim of 46.875 MHz timing. A later specification may replace the rate.
It may not read the wall clock.

The library borrows the caller's bytes. The command is the host that
opens a path, applies the default budget, and calls the library.
`ultra-z64 header` arrives with the cartridge wave. `ultra-z64 run` arrives
with the run wave. RDRAM is 4 MiB unless the caller asks for 8 MiB.
Those are the only two sizes.

The library MUST NOT link a window framework or a GPU framework. The
command, on macOS, MAY link AppKit and show a window of a frame the
library has already presented. The command, on Linux, MAY link libc and
load GTK 4 and ALSA at run time to show the same window. It links
neither of them at build time, and it reports that it cannot open a
window when GTK 4 or a display is missing. The Linux window MAY hold a
shown frame for its share of a second. The library still does not read
the wall clock. On any other system the command reports that it cannot
open a window. The window displays that frame. It is not a GPU
rasterizer. The RSP, the RDP, cartridge save, and audio are named in
`specs/ROADMAP.md` and are specified only when their wave starts.

These wait for their own specification: a dynamic translator, high-level
RSP microcode, the CIC 6105 runtime challenge, the 64DD, a mouse, the
voice unit, the transfer pak, a keyboard, a rumble pak, the RI and RDRAM
chip registers, cache tags, watchpoint exceptions, bus-error exceptions,
video scaling and interlace, the misaligned PI DMA quirk, and the iQue
Player.

## Development Workflow

Work follows Spec Kit. The order of waves is `specs/ROADMAP.md`. A wave
is one directory under `specs/`, produced by `/speckit-specify`, then
`/speckit-plan`, `/speckit-tasks`, and `/speckit-implement`.
`/speckit-clarify` runs when a requirement is ambiguous.
`/speckit-analyze` runs after tasks and before implementation.
`/speckit-converge` reconciles a landed wave with the tree.

A later wave MUST NOT be implemented before the waves it depends on.
Waves edit the same library and are implemented one at a time, in the
roadmap order.

A change is acceptable only when all of the following hold:

- It complies with Principles I–V.
- `zig build test` passes.
- A behavior an earlier wave's fixtures already pin still matches those
  fixtures.
- A new third-party dependency is rejected. An algorithm implemented in
  this repository, because the standard library does not provide it, is
  named in that wave's plan.

Reviewers reject a change that treats a reserved encoding as a different
opcode, reads the wall clock, returns zero for an unmapped address,
checks in boot firmware or a commercial cartridge, or links C. The
command's AppKit link on macOS and its libc link on Linux, both named in
the Product section, are the exceptions.

## Governance

This constitution supersedes informal decisions about instructions,
unmapped access, boot firmware, and what the tests are allowed to call.
Specs, plans, and tasks MUST be checked against it before
implementation. If a proposal conflicts with a principle, the principle
wins unless this document is amended first.

Amendments change this file, state the version bump, and list which
principles changed. Versioning is semantic:

- MAJOR: a principle is removed or redefined so existing decisions no
  longer comply.
- MINOR: a new principle or a materially expanded rule.
- PATCH: wording that does not change what is required.

Ratification and amendment dates use ISO `YYYY-MM-DD`. Compliance is
reviewed on every change to instruction execution, the address map, boot,
or the test gate.

**Version**: 1.2.0 | **Ratified**: 2026-12-14 | **Last Amended**: 2026-12-18
