# ultra64 waves

ultra64 is a Nintendo 64 player: a library and an `ultra64` command, in
Zig 0.16.0, with no C code and no emulator beside this repository.

## Where we are

Waves 001 through 014 are implemented. `zig build test` passes.
`ultra64 run FILE --frames 1 --out FRAME.ppm` boots a cartridge and
writes a PPM. The RSP has the scalar instruction set and the vector
unit. An RDP command list is a trace. Fill and copy rectangles paint
the presented frame. Round 2 continues one wave at a time.

Waves 015 through 024 are planned below and are specified one at a
time. `.specify/feature.json` points at `specs/015-rdp-texture`. The
next Spec Kit command is `/speckit-specify` on that wave.

Principles are in `.specify/memory/constitution.md`. Fixtures are images
this repository builds. `roms/` is a local drop folder and is ignored.
`zig build test` does not open it and does not launch another emulator.

Waves edit the same library, so they are implemented in the order below,
one at a time. A wave may land only after every wave in its "Depends on"
column has landed.

## Round 1 — a cartridge draws a frame with the CPU

The CPU, the buses, the boot sequence, the controller, and the video
interface. No RSP program runs. No RDP command is decoded. A small
program written for this repository copies itself into memory, fills a
rectangle, and waits for blank. The pinned frame is that rectangle.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 001 | `specs/001-cartridge` | — | The package. A cartridge image and its header. `ultra64 header`. |
| 002 | `specs/002-bus` | 001 | RDRAM and the cartridge window. kseg0 and kseg1. |
| 003 | `specs/003-integer-cpu` | 002 | The VR4300 integer instruction set, delay slots, HI and LO. |
| 004 | `specs/004-exceptions` | 003 | Coprocessor 0 and exceptions, including the timer. |
| 005 | `specs/005-tlb` | 004 | The 32-entry TLB and translated segments. |
| 006 | `specs/006-fpu` | 004 | The floating-point unit. |
| 007 | `specs/007-boot` | 001, 002, 004 | High-level boot. No boot ROM in the tree. |
| 008 | `specs/008-dma-pad` | 002, 003 | PI DMA and four controller ports. |
| 009 | `specs/009-video` | 002, 004 | A presented frame and the video interrupt. |
| 010 | `specs/010-run` | 007, 008, 009 | `ultra64 run`. One budget, one pinned frame. |

005 and 006 both sit on 004 and do not need each other. 007 does not need
005 or 006: its program runs from kseg0. Implement them in the table
order anyway. 010 does not need 005 or 006 for its fixture. They are in
this round because a later cartridge that uses them needs the pins first.

An early wave's exit fixture uses only behavior that later waves keep.
Unaligned access, a reserved encoding, and overflow are rejected before
wave 004 and become exceptions in 004. No earlier fixture contains them.
The permanent unknown address, used by the 002 pin, is physical
`0x04900000`. No wave in this roadmap maps it.

## What each wave keeps

### 001 — Cartridge

`build.zig` and `build.zig.zon` exist. The module is `ultra64`. The
compiler is Zig 0.16.0. The caller passes bytes. The library does not
open a path.

Three layouts of one image are accepted. The first word selects the
layout: `80 37 12 40` is big-endian and is kept, `37 80 40 12` is
restored by swapping each pair of bytes, `40 12 37 80` is restored by
reversing each group of four bytes. Any other first word is already
big-endian. A restored image shorter than 64 bytes is an error. A
pair-swapped image whose length is odd is an error. A word-swapped image
whose length is not a multiple of four is an error.

The header fields are the 64 bytes at the start of the restored image:
the four bus bytes, the clock word, the entry word, the SDK word, the
eight check bytes, the 20-byte title, the four-character game code, and
the version byte. The title is reported as those 20 bytes. The command
prints one pinned line per field.

Exit test: the three layouts of the fixture produce the same fields, and
`ultra64 header` matches the pinned text. A 63-byte image is an error.

### 002 — Bus

RDRAM is 4 MiB, or 8 MiB when the caller asks. Those are the only sizes.
The cartridge window begins at physical `0x10000000` and is as long as
the restored image. A write into that window is an error. kseg0 and
kseg1 drop the top three bits. Every other virtual address is an error
until the TLB wave.

A load or store is 1, 2, 4, or 8 bytes, naturally aligned, big-endian. A
word store of `0x01020304` at address 0 writes the bytes `01 02 03 04`.
An address outside RDRAM and outside the cartridge window is an error
that names the address, including the RCP registers this round has not
reached yet.

Exit test: a word written in RDRAM reads back. The first word of the
cartridge reads back through kseg1 at `0xB0000000`. Physical `0x04900000`
is an error. The 4 MiB machine rejects an address the 8 MiB machine
accepts.

### 003 — Integer CPU

The integer VR4300, running against the bus from 002. The caller sets
the program counter. The contract lists every integer instruction this
wave retires. A delay slot runs first. A likely branch that falls
through skips the slot, and a faulting instruction in that slot does not
fault. A load result is available to the next instruction. HI and LO
hold multiply and divide results. A link load records the address. A
link store succeeds only when the link is still set and the address
matches. Any other store clears the link.

A reserved encoding, a system call, a break, a trap that fires, a
coprocessor instruction, and an unaligned access stop the run. The
destination they would have written is unchanged. Wave 004 replaces that
stop with an exception. Division by zero completes and writes the
quotient and remainder named in the contract. `CACHE` and `SYNC` retire
and change no register and no memory. A branch in a delay slot stops the
run, and wave 004 does not redefine that case.

Exit test: the fixture's registers and one memory word match the pin
after a counted run. The taken branch executes its slot. The untaken
likely branch skips a slot that would have faulted. A link store after
an ordinary store fails and leaves memory unchanged.

### 004 — Exceptions

Coprocessor 0 and the exception entry the manual defines. The general
vector is `0x80000180`, or `0xBFC00380` when the boot-vector bit is set.
Return from exception clears the exception level and resumes at the
exception program counter, which points at the branch when the fault was
in a delay slot.

This wave raises: interrupt (the timer), address error on load and
store, system call, break, reserved instruction, coprocessor unusable,
integer overflow, and trap. A reserved encoding from wave 003 now enters
the handler instead of stopping. The timer compare bit sets when Count
reaches Compare. Count advances by one per retired instruction. Reset,
soft reset, bus error, cache error, and watchpoint exceptions are not
raised. Their registers still hold the values written to them.

PRId reads `0x00000B22`. The contract names the reset value of Config and
Status.

Exit test: a system call from a known instruction lands at the general
vector with the system-call code, and the return resumes at the
following instruction. An adding instruction that overflows leaves the
destination unchanged and lands in the handler. With the timer unmasked,
one interrupt is taken when Count reaches Compare. The wave 003 fixture
still matches.

### 005 — TLB

Thirty-two entries. The page mask, both entry words, the entry high
word, index, wired, and random. Read, write indexed, write random, and
probe. Random decrements once per retired instruction and stays in the
range from Wired to 31.

kseg0 and kseg1 stay direct maps. The user segment and kseg2/kseg3 go
through the TLB. A miss uses the TLB refill vector `0x80000000` when the
exception level is clear, and the general vector when it is already set.
A 64-bit address space, when that status bit is set, uses the extended
refill vector `0x80000080` on a miss. A valid bit of zero is an invalid
exception, not a miss. A store to a page whose dirty bit is clear is a
modification exception. The global bit matches any address space id. A
user-mode access to a kernel address is an address error.

Exit test: a mapped page translates. A missing page enters the refill
vector and the handler installed by the fixture returns. A store to a
clean page enters the modification handler. The wave 003 fixture still
matches.

### 006 — FPU

Thirty-two floating-point registers. The implementation register reads
`0x00000B00`. The control register selects the rounding mode. With the
FR bit clear, odd singles occupy the high half of the even double. With
FR set, each register is its own double. Both modes work. The boot state
sets FR.

Add, subtract, multiply, divide, square root, absolute value, move, and
negate, in single and double precision. Conversions among single,
double, 32-bit integer, and 64-bit integer, including truncating,
ceiling, floor, and round-to-integer. Comparisons and the true and false
branches, including the likely forms, with a delay slot. Moves between
the integer registers and the floating-point registers, and loads and
stores of singles and doubles.

A denormal operand or a denormal result raises the unimplemented
operation. The core does not flush a denormal to zero. If that enable
bit is set, the floating-point exception is taken. Coprocessor 1 with
its enable clear raises coprocessor unusable.

Exit test: the pinned bit patterns match for a double add, a double
divide, a compare, and one quiet NaN. A denormal operand enters the
unimplemented handler. A true branch executes its delay slot.

### 007 — Boot

A cold boot from the cartridge bytes and a chip identity the caller
names. The identities are 6101, 6102, 6103, 6105, 6106, 7102, and
homebrew. The repository does not contain a boot ROM. The game bytes
from offset `0x1000` are copied to the physical address of the entry
point, up to 1 MiB, and no further than RDRAM. The entry point is the
header word, then adjusted: 6103 subtracts `0x100000`, 6106 subtracts
`0x200000`, 7102 uses `0x80000480`, and the others use the header word.

The boot-info words at physical `0x300` are written as the contract
lists: video standard, cartridge, ROM base `0xB0000000`, cold reset, the
chip number, and the memory size. The program counter is the adjusted
entry. The stack pointer is `0xFFFFFFFFA4001FF0`. The five boot registers
hold the ROM type, the video standard, the reset type, the chip seed,
and zero. Every other integer register is zero. Status is `0x34000000`.
Config is `0x7006E463`. Count and Compare are zero.

The video standard defaults to NTSC. PAL and MPAL are caller choices. A
region letter in the game code does not change the standard by itself.
PIF ROM reads are not part of this wave.

Exit test: after boot of the homebrew fixture, the program counter, the
boot-info words, the five boot registers, and the first copied word
match the pin. A 6103 identity subtracts `0x100000` from the header
entry. No fixture file is a commercial cartridge.

### 008 — DMA and controllers

PI DMA and the serial interface. A write to the PI write-length register
copies from the cartridge bus into RDRAM. A write to the PI read-length
register copies from RDRAM to the cartridge bus. The length is the low
24 bits plus one. The RDRAM address is 8-byte aligned and the cartridge
address is 2-byte aligned. Any other alignment is an error. The
misaligned first-block quirk is unscheduled. The domain-1 timing
registers take the three configuration bytes from the header.

The 64 bytes at physical `0x1FC007C0` are PIF RAM. Reads of the PIF ROM
region below that return zero. A 64-byte serial DMA in either direction
moves those bytes. When the last PIF byte asks to run the joybus block,
each present controller answers a status query and a pad read. An absent
port sets the no-device bit. A pak command on a controller with no pak
returns a device error. The button bits are the contract's map. The
stick is the caller's signed sample. The default sample is port 1
present, buttons up, stick centered, and ports 2 to 4 absent.

Exit test: 32 bytes copied from the cartridge into RDRAM match. A pad
read with A held returns the A bit and the stick bytes. An empty port
sets the no-device bit.

### 009 — Video

The video interface presents one frame from RDRAM, and the MIPS
interface delivers the video interrupt. This wave presents a blank
screen, a 16-bit frame, and a 32-bit frame. Other pixel sizes are an
error. Scale values other than the identity values in the contract are
an error. Gamma, dedither, and interlace are ignored and left for a
later specification. Width is the width register. Height is half the
distance between the vertical start and end fields, as the contract
defines.

A 16-bit pixel expands to eight-bit channels by repeating the top bits.
A 32-bit pixel is stored in memory as red, green, blue, alpha. The
origin is a physical RDRAM address.

The video line counter advances under the run wave. In this wave a test
may write the line register. When the line equals the interrupt line,
the video bit in the interrupt register sets. The mask register uses the
paired set and clear bits the contract lists. If that mask bit, the
coprocessor interrupt mask, and the master interrupt bit are set, and no
exception is already active, the CPU takes an interrupt.

Exit test: an 8 by 8 pattern stored by the CPU matches the presented
pixels. One video interrupt is taken when the line matches. The unknown
address from wave 002 still errors.

### 010 — Run

One call runs a booted cartridge until a number of vertical blanks, or
until the instruction budget runs out, whichever comes first. The caller
always supplies a budget. The controller sample is the one given to that
call. Count advances. The video line advances. On NTSC the vertical
period is the value in the vertical sync register.

`ultra64 run` opens a path, boots, runs one blank, and writes a PPM.
The library returns the pixels and does not open a path.

Exit test: the in-repository program, after one blank, presents the
pinned rectangle. A second run with the same bytes and the same sample
presents the same pixels. The wave 003 fixture still matches.

## Round 2 — the RCP

011 through 014 have landed. 015 through 018 are specified one at a
time, in the table order. 016, 017, and 018 do not depend on 015.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 011 | `specs/011-rsp-scalar` | 010 | RSP DMEM, IMEM, and the scalar instruction set. |
| 012 | `specs/012-rsp-vector` | 011 | The RSP vector unit. |
| 013 | `specs/013-rdp-commands` | 011 | RDP commands as a trace. No pixels. |
| 014 | `specs/014-rdp-rect` | 009, 013 | Fill and copy rectangles in the presented frame. |
| 015 | `specs/015-rdp-texture` | 014 | Textured triangles. |
| 016 | `specs/016-audio` | 008 | Audio samples returned to the caller. |
| 017 | `specs/017-save` | 008 | EEPROM, SRAM, and Flash, by caller choice or the homebrew header. |
| 018 | `specs/018-window` | 010 | The macOS window pin for the frame from 010. |

### 015 — Textured triangles

One triangle, one-cycle mode, nearest 16-bit texels, no perspective and
no depth. The texture is loaded with the block load wave 014 already
accepts. A pixel outside the triangle is unchanged. Fill and copy
rectangles keep the pixels wave 014 pinned.

This wave carries a stop rule. If the pinned triangle does not match,
the wave ends Stopped, 014 is unchanged, and textured triangles stay
rejected. Later waves in this roadmap do not depend on 015.

Exit test: a 2 by 2 texture on one triangle matches the pinned pixels.
The fill rectangle and the copy rectangle still match. The wave 012
vector sum still matches.

### 016 — Audio

The audio interface returns 16-bit stereo samples to the caller. A
length write finishes the copy before it returns, as the parallel
interface does. The library does not open a device, and the command
does not play the samples. The rate field is stored and reported. Time
is a count of samples, not the wall clock.

Exit test: 32 samples copied from RDRAM match the caller's bytes, and a
second run matches. The audio interrupt bit sets when that length is
consumed. The wave 014 fill rectangle still matches.

### 017 — Save

EEPROM, SRAM, and Flash. The caller names the kind, or the homebrew
header byte the contract names selects it. The library borrows the save
bytes and does not open a path. A write through the joybus path, for
EEPROM, or through the cartridge bus, for SRAM and Flash, is visible to
the matching read. An unknown kind is an error before any save byte
changes.

Exit test: one byte written to each of the three kinds reads back. A
fourth kind changes nothing. No fixture file is a commercial save.

### 018 — Window

The command already opens a window on macOS and refuses one elsewhere.
This wave pins that behavior. It does not add a second window system.
The library still links no window framework. The command on macOS links
AppKit, shows the frame from 010, and waits until the window closes.
On any other system the command reports that it cannot open a window
and does not link AppKit.

Exit test: the rectangle fixture's pixels are the pixels the window
shows. A non-macOS build of the command exits with the documented line
and does not present a window. The library tests do not open one.

## Round 3 — one frame from the RSP

Specified after 018, one wave at a time. None of these waves require
015. A triangle stays unpainted unless 015 landed and matched.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 019 | `specs/019-dp-sync` | 013, 014 | Full sync finishes, and the DP interrupt is raised. |
| 020 | `specs/020-primitive` | 014 | A one-cycle rectangle in primitive color. |
| 021 | `specs/021-depth` | 020 | A 16-bit depth compare between two rectangles. |
| 022 | `specs/022-rsp-task` | 012, 019 | The CPU starts the RSP and sees the break. |
| 023 | `specs/023-blend` | 020 | One pinned blend of two colors. |
| 024 | `specs/024-rsp-frame` | 014, 022 | A fixture RSP program paints the fill rectangle. |

### 019 — DP sync

Full sync and pipe sync complete before the write that starts the list
returns. Busy reads clear at that point. Full sync sets the DP
interrupt bit. A list in DMEM is still accepted. Fill and copy
rectangles paint as they do now.

Exit test: after the fixture list, the DP interrupt bit is set and busy
is clear. The fill rectangle's pixels still match.

### 020 — Primitive color

One-cycle mode with primitive color and no texture. The rectangle is
the same shape as the fill pin. A triangle still writes no pixel. This
wave does not sample a texel and does not read a texture.

Exit test: a primitive color of red presents the same 8 by 8 red
rectangle as the fill pin. A one-cycle rectangle of green leaves a
pixel outside it unchanged.

### 021 — Depth

A 16-bit depth image. The compare is unsigned, and the contract names
which result writes the color and the depth. Two rectangles share the
same pixels. The nearer one is the one that remains. An equal depth
does not replace the color when the compare says so.

Exit test: red at depth 1, then green at depth 2, leaves red. The same
pair with green nearer leaves green. The wave 020 rectangle, drawn
with no depth image, still matches.

### 022 — RSP task

The CPU writes a scalar program into instruction memory, clears halt,
and waits for break. The program adds two data-memory words, stores the
sum, and breaks. The main processor sees the sum and the RSP interrupt.
No display list runs.

Exit test: the stored sum matches the wave 011 scalar pin, and the RSP
interrupt bit is set. The main processor is not stopped. The wave 012
vector sum still matches.

### 023 — Blend

One-cycle mode blends the primitive color with the pixel already in the
color image. The contract names the one blend equation. No texture, no
coverage wrap, and no dither. A pixel outside the rectangle is
unchanged.

Exit test: red blended with green at the named half is the pinned
channel triple. A second run matches. The unblended primitive rectangle
from wave 020 still matches.

### 024 — RSP frame

A program written in the test, not a commercial microcode, builds the
fill-rectangle list and starts the display processor, then breaks. The
CPU run presents that frame. The program uses only instructions and
commands earlier waves retire. It does not draw a triangle.

Exit test: after the pinned instruction count and one blank, the
presented pixels match the wave 014 red rectangle. A second run with
the same bytes matches. The wave 003 fixture still matches.

## Still unscheduled

Each of these needs its own specification. Adding one amends the product
section when the constitution currently excludes it.

- A dynamic translator.
- An RSP microcode path that does not execute the RSP instruction set.
- The CIC 6105 runtime challenge. Wave 007 may still boot a 6105
  cartridge. The challenge itself is not implemented.
- The 64DD.
- A mouse, the voice unit, the transfer pak, a keyboard, and a rumble pak.
- The RI and the RDRAM chip registers. Boot writes the memory size
  software reads and does not program those chips.
- Cache tags. `CACHE` retires and changes nothing.
- Watchpoint exceptions and bus-error exceptions.
- Video scaling, interlace, gamma, and dedither.
- The misaligned PI DMA first-block quirk.
- The iQue Player.

## Active feature

`specs/015-rdp-texture`. Waves 001 through 014 are implemented. The next
Spec Kit command is `/speckit-specify`.
