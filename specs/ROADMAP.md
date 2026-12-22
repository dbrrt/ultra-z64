# ultra64 waves

ultra64 is a Nintendo 64 player: a library and an `ultra64` command, in
Zig 0.16.0, with no C code and no emulator beside this repository.

## Where we are

Waves 001 through 104 are implemented. `zig build test` passes.
`ultra64 run FILE --frames 1 --out FRAME.ppm` boots a cartridge and
writes a PPM. The RSP has the scalar instruction set and the vector
unit. An RDP command list is a trace. Fill, copy, and one-cycle
primitive rectangles paint the presented frame. A smaller 16-bit depth
wins. One one-cycle textured triangle paints nearest 16-bit texels. A
length write copies 16-bit stereo samples into the caller buffer. The
caller can lend EEPROM, SRAM, or Flash. The main processor can start
the scalar RSP program and see the break. A one-cycle rectangle can
blend the primitive color with the stored pixel at half. An RSP
program builds the fill list, starts the display processor, and the
run presents that red rectangle. An RSP program multiplies, takes a
likely branch, stores part of a word, and presents a one-cycle texture
rectangle. After 1215 retired instructions that frame is the four
texels of the copy pin. The video interrupt stays set until the
current-line register is written, and that write does not move the beam.
An interrupt between a link load and its store fails the store, and
the retry writes. A read of the pending register still returns the
video bit after the line has moved. The handler's read of Cause still
has the RCP bit set. A read of the current line is the beam. A second
RSP copy replaces the first, and busy and full read 0. Six vector
opcodes pack one eight-lane result. A shaded triangle can be flat or
can change along one edge. Intensity bytes, four-bit intensity, and a
four-bit color index paint. A texture step of two texels skips one.
Environment color, one channel multiply, alpha compare, depth on that
triangle, and one two-cycle half blend are pinned. Load Block copies
intensity bytes. Sync Load retires. An RSP program uses one vector
move and presents the texture row after 1219 retired instructions.
Domain-1 release and the four domain-2 words read back. A reset
clears the PI error bit and leaves the interrupt. SRAM moves both
ways. A write aimed at the ROM copies nothing. The MI version word
reads `0x02020102`. A no-op and Sync Tile leave the fill rectangle.
Fog, blend, key, and convert words are stored and do not change the
pinned colors. Load TLUT paints index 0 red and index 1 green.
Intensity-alpha texels and one 32-bit texel paint. A YUV tile writes
nothing. Vector byte, half, long, double, and quad loads and stores
match. A no-op leaves the lane. Moves and flag packs match. Reciprocal
of one leaves `0xC000` in the lane and `0x7FFF` in the divider output. A skipped DMA row leaves the gap, and a row
from `0xFF8` wraps. Flash reads eight bytes, and a Flash write fills
the buffer. An RSP link is 8. A signed half load of `0xFF80` reads
`0xFFFFFF80`. A finished cartridge copy leaves the busy bit set for
256 retired instructions, then raises the PI interrupt. A Load Block
with a line step places the next group on the next line, including
when the tile mask is set. A list that ends in the middle of a
rectangle keeps the commands that fit and does not stop. A full field
takes 1488 retired instructions per line, and the first store of that
field starts halfway down. A short field stays at 32 instructions per
line.

A status block that starts with FF answers 80 00 00, and a blank
EEPROM read returns FF. Each blank is handed to the command while
the run is still going. Held A and D-up are button bits `0x8800`.
A depth triangle whose top is in the low half paints the four texels.
A window run is not cut off after two blanks. A CPU stop names the PC
on stderr and exits 1. An absent cart domain at `0x06000000`–
`0x07FFFFFF` reads as zero. A refused RDP command does not stop the
CPU. The OoT Europe logo probe is not a fixture. File-open guesses CIC,
video, and 8 MiB from the cartridge. Load Tile accepts fractional corners.
`.specify/feature.json` points at `specs/108-n-delta`.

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

011 through 018 have landed. 016, 017, and 018 do not depend on 015.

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

019 through 024 have landed. None of these waves require 015. A triangle stays unpainted
unless 015 landed and matched.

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

## Round 4 — a textured rectangle from the RSP

025 through 030 have landed. 025, 026, and 027 sit on 011 and do not
need each other. 028 does not need 015: a triangle stays as 015 left
it.

An encoding that 011 stops can retire in this round. The 011 fixture
still matches. No wave here runs a commercial microcode or a cartridge
from `roms/`.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 025 | `specs/025-rsp-mult` | 011 | RSP multiply and divide, and the shifts 011 left stopped. |
| 026 | `specs/026-rsp-likely` | 011 | RSP likely branches. An untaken slot is skipped. |
| 027 | `specs/027-rsp-partial` | 011 | LWL, LWR, SWL, and SWR. |
| 028 | `specs/028-tex-rect` | 014 | A one-cycle texture rectangle, nearest 16-bit texels. |
| 029 | `specs/029-clamp` | 028 | Clamp, with mask 0, repeats the edge texel. |
| 030 | `specs/030-rsp-tex` | 024, 025, 026, 027, 028 | A fixture RSP program paints that rectangle. |

### 025 — RSP multiply

MULT, MULTU, DIV, DIVU, and the moves to and from HI and LO. The
product is 32 by 32. Division by zero completes and writes the
quotient and remainder the contract names. SLL, SRL, and SRA with a
nonzero rs retire as the shift; rs is ignored. A vector instruction
is unchanged.

Exit test: the pinned product and the pinned quotient match. A shift
whose rs is nonzero matches the same shift with rs zero. The wave 011
scalar sum still matches.

### 026 — RSP likely

BEQL, BNEL, BLEZL, BGTZL, BLTZL, and BGEZL. A taken branch runs the
delay slot. An untaken branch skips it, and a faulting instruction in
that slot does not run. A branch in a delay slot still stops the run.
The link forms write the link either way.

Exit test: a taken likely branch runs its slot, and an untaken one
skips a slot that would have stopped the run. The wave 011 delay-slot
fixture still matches.

### 027 — RSP partial word

LWL, LWR, SWL, and SWR. The address is the low 12 bits of data memory
and may be misaligned. A partial load merges into the destination and
leaves the bytes it does not cover unchanged. A partial store writes
only the bytes it covers. The load result is available to the next
instruction.

Exit test: two partial loads assemble the pinned word. A partial store
leaves the other bytes of that word unchanged. The wave 011 misaligned
load still matches.

### 028 — One-cycle texture rectangle

One-cycle mode, opcodes `0x24` and `0x25`, nearest 16-bit texels, no
perspective. The texture is loaded with the block load wave 014
already accepts. The step is the copy step, one texel per pixel. The
texel replaces the pixel. The rectangle is the same shape as the copy
pin. A step other than that one writes nothing and stops the run.
Fill, copy, and the primitive rectangle keep the pixels already
pinned.

Exit test: the four texels of the copy pin appear in a one-cycle
rectangle. A pixel outside it is unchanged. The copy rectangle still
matches.

### 029 — Clamp

The tile may set clamp on s, on t, or on both, with mask 0. A sample
past the edge repeats the edge texel. Mirror, a nonzero shift, a
nonzero mask, and perspective stay refused and write nothing. The
unclamped rectangle from 028 still matches.

Exit test: one pixel past the last texel repeats that texel. A tile
with mirror set writes nothing. The wave 028 rectangle, on a tile with
clamp clear, still matches.

### 030 — RSP texture rectangle

A program written in the test, not a commercial microcode, uses one
multiply, one likely branch, and one partial store. It then builds the
one-cycle texture rectangle and starts the display processor. The CPU
run presents that frame. The program uses only instructions and
commands earlier waves retire. It does not draw a triangle.

Exit test: after 1215 retired instructions and one blank, the
presented pixels match the wave 028 rectangle. A second run with the
same bytes matches. The wave 024 fill rectangle still matches.

## Round 5 — the video interrupt stays

031 has landed.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 031 | `specs/031-vi-latch` | 009, 010 | The video interrupt stays set until the line register is written. |

### 031 — Video latch

The run loop advances the current line. When that line equals the
interrupt line, the video bit sets and stays set after the line moves
on. A write to the current-line register clears the bit and does not
change the line. The beam keeps going, so a later line can reach the
vertical sync value.

Exit test: line 2 with interrupt line 2 sets the video bit. Line 3
leaves the bit set. A write of the current-line register clears it and
leaves the line at 3. The wave 010 rectangle still matches.

## Round 6 — a retrace the handler can read

032 through 036 have landed. None of these waves draws a cartridge
from `roms/`.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 032 | `specs/032-link-retry` | 004 | An interrupt between a link load and its store fails the store. The retry writes. |
| 033 | `specs/033-pending-read` | 031 | A read of the pending register still returns the video bit after the line moves. |
| 034 | `specs/034-cause-read` | 031 | The handler's read of Cause still has the RCP bit set. |
| 035 | `specs/035-line-read` | 031 | A read of the current line is the beam, after a clearing write. |
| 036 | `specs/036-dma-busy` | 011 | After a finished RSP copy, busy and full read 0, and a second copy matches. |

### 032 — Link retry

A link load records the physical address. An interrupt before the link
store clears that record. The store writes 0 to its register and does
not write memory. The same pair, run again after the handler returns,
writes the word.

Exit test: the word is still 7 after the failed store, and the register
is 0. The retry writes `0x11` and the register is 1. The timer fixture
from wave 004 still matches.

### 033 — Pending read

The video bit stays set when the line moves, as wave 031 pinned. A
read of the pending register returns that bit. The clearing write then
drops it.

Exit test: interrupt line 2, current line 3, the pending read has bit
3 set. The write of the current-line register clears it and leaves the
line at 3.

### 034 — Cause read

The handler reads Cause with a coprocessor move. Bit 10 is set. The
exception code is 0. The bit stays set until the video bit is cleared.

Exit test: the first instruction of the handler reads Cause and the
value has bit 10 set and an exception code of 0. The wave 032 retry
still matches.

### 035 — Line read

A read of the current-line register returns the beam. The write that
clears the video bit does not change what the next read returns.

Exit test: the beam is 3. The clearing write leaves the read at 3.
Wave 031's bit behavior still matches.

### 036 — DMA busy

A copy into instruction memory finishes inside the length write. Busy
and full read 0. A second copy of a different word replaces the first.
The RSP stays halted through both copies.

Exit test: the first word of instruction memory is the second copy.
Busy and full are 0. The wave 011 sum still matches.

## Round 7 — pack a vector, then shade

037 through 043 have landed. 037 does not change a scalar sum. 038
does not sample a texel.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 037 | `specs/037-vext` | 012 | Vector extract and insert. One pinned 8-lane result. |
| 038 | `specs/038-shade` | 015 | A one-cycle triangle with one constant shade color. |
| 039 | `specs/039-lerp` | 038 | One edge of that triangle interpolates two colors. |
| 040 | `specs/040-i8` | 028 | An 8-bit intensity texel expands to a gray pixel. |
| 041 | `specs/041-i4` | 040 | A 4-bit intensity texel. |
| 042 | `specs/042-ci4` | 040 | A 4-bit index and a 16-entry table of 16-bit texels. |
| 043 | `specs/043-step` | 028 | A texture rectangle whose horizontal step skips a texel. |

### 037 — Vector extract and insert

Six compute opcodes pack lanes between two vectors. The contract names
each opcode and the lanes of one pinned result. An opcode outside that
list still stops the run. Scalar sums and the multiply from wave 025
stay as they are.

Exit test: the eight lanes match the pin. A second run matches. The
wave 012 vector sum still matches.

### 038 — Constant shade

One-cycle mode, a triangle with shade and no texture, no depth. Every
covered pixel is the pinned color. A pixel outside the triangle is
unchanged. The textured triangle from wave 015 stays as it was.

Exit test: the covered pixels are that one color. A pixel outside is
unchanged. The wave 015 triangle still matches.

### 039 — One interpolated edge

The same triangle carries two colors. The contract names the color at
each end of one edge and the color of the pixel in the middle. No
perspective and no texture.

Exit test: the two ends and the middle pixel match. The constant-shade
triangle from wave 038 still matches.

### 040 — Intensity, eight bits

One byte in texture memory expands to a gray pixel: the byte is copied
into red, green, and blue, and alpha is 0. The rectangle is the
one-cycle texture rectangle. A 16-bit texel load still matches wave 014.

Exit test: bytes 0, 128, and 255 present as those grays. The wave 028
row still matches.

### 041 — Intensity, four bits

Two texels share a byte. The high nibble is the even texel. Each nibble
`abcd` expands to `abcdabcd` in red, green, and blue.

Exit test: the byte `0xF0` presents white, then black. The wave 040
gray row still matches.

### 042 — Four-bit color index

A 4-bit index selects one of 16 16-bit texels in a table. The selected
texel replaces the pixel. An index past the table writes nothing and
stops the run.

Exit test: index 0 is red and index 1 is green. An index of 16 writes
nothing. The wave 041 pair still matches.

### 043 — A wider step

The one-cycle texture rectangle accepts one step other than one texel
per pixel. The contract names that step. The pixel takes the texel the
step lands on. Any other step still writes nothing and stops the run.

Exit test: the named step paints every other texel of the wave 028
row. The one-texel step still matches.

## Round 8 — color a tile

044 through 051 have landed. A triangle stays as 039 left it unless
the wave names a triangle.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 044 | `specs/044-env` | 020 | Environment color replaces the pixel in a one-cycle rectangle. |
| 045 | `specs/045-modulate` | 028, 020 | One channel of the texel times the primitive color. |
| 046 | `specs/046-alpha` | 028 | Alpha compare leaves a clear pixel unchanged. |
| 047 | `specs/047-z-tri` | 021, 039 | A triangle writes depth and loses to a nearer rectangle. |
| 048 | `specs/048-two-cycle` | 023 | One two-cycle rectangle uses the half blend from wave 023. |
| 049 | `specs/049-load-i8` | 040 | Load Block of intensity bytes. |
| 050 | `specs/050-sync-load` | 013 | Sync Load retires and paints nothing. |
| 051 | `specs/051-rsp-pack` | 030, 037 | A fixture RSP program uses one extract and paints the wave 028 row. |

### 044 — Environment color

One-cycle mode, a rectangle, no texture. The color is the environment
color. A pixel outside the rectangle is unchanged. The primitive
rectangle from wave 020 stays red when the environment color is not
the color being drawn.

Exit test: an environment color of green presents the 8 by 8 green
rectangle. The uncolored primitive rectangle still matches.

### 045 — Modulate

One channel of a 16-bit texel is multiplied by the matching primitive
channel. The contract names the shift. The other channels stay 0 in
the fixture. No second equation.

Exit test: the pinned channel matches. A pixel outside the rectangle
is unchanged. The unmodulated wave 028 row still matches.

### 046 — Alpha compare

When alpha compare is set, a texel whose alpha bit is clear does not
replace the pixel. A texel whose alpha bit is set does. Compare stays
off for the wave 028 row.

Exit test: a clear texel leaves the pixel, and a set texel replaces
it. The wave 028 row, with compare clear, still matches.

### 047 — Depth on a triangle

The interpolated triangle writes a 16-bit depth. A later rectangle
with a nearer depth keeps its color. A farther rectangle does not.
The depth rules from wave 021 still name which result wins.

Exit test: the triangle's color remains when the rectangle is farther.
The rectangle's color remains when it is nearer. The wave 021 pair,
with no triangle, still matches.

### 048 — Two-cycle half blend

Two-cycle mode, one rectangle, no texture. The blend is the half sum
from wave 023. One-cycle mode is unchanged. A mode this wave does not
name writes nothing and does not stop the run.

Exit test: red blended with green at half is the wave 023 triple.
The one-cycle unblended rectangle still matches.

### 049 — Load intensity bytes

Load Block copies intensity bytes into texture memory. The count and
the refusal rules match the 16-bit block load, counted in bytes. A
load past texture memory writes nothing.

Exit test: four bytes land at the start of texture memory. A load
that does not fit writes none of them. The wave 040 gray row still
matches.

### 050 — Sync Load

Sync Load retires. It paints no pixel and does not stop the run. The
following rectangle still paints. Full sync still sets the DP bit, as
wave 019 pinned.

Exit test: a list with Sync Load and then the fill rectangle matches
the fill pin. The DP bit is clear until full sync.

### 051 — RSP pack

A program written in the test uses one extract from wave 037, then
builds the one-cycle texture rectangle and starts the display
processor. The CPU run presents that row. The program does not draw
a triangle.

Exit test: after 1219 retired instructions and one blank, the pixels
match the wave 028 row. A second run matches. The wave 030 count of
1215 and its row still match.

## Round 9 — a boot write must not stop

052 through 058 have landed. None of these waves draws a cartridge
from `roms/`. A write of a named register stores that word. Physical
`0x04900000` stays an error.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 052 | `specs/052-pi-rls` | 008 | Domain-1 release reads back. |
| 053 | `specs/053-pi-dom2` | 052 | The four domain-2 timing words read back. |
| 054 | `specs/054-pi-reset` | 008 | Reset clears the error bit and leaves the interrupt. |
| 055 | `specs/055-sram-in` | 017 | Eight SRAM bytes land in RDRAM. |
| 056 | `specs/056-sram-out` | 055 | Eight RDRAM bytes land in SRAM. |
| 057 | `specs/057-rom-write` | 008 | A write aimed at the ROM copies nothing. |
| 058 | `specs/058-mi-ver` | 009 | The version word reads `0x02020102`. |

### 052 — Domain release

The domain-1 release word stores and reads back. A write does not
start a copy. The latency word is unchanged.

Exit test: release reads `0x12`. Latency stays `0x40`.

### 053 — Domain two

The four domain-2 words store and read back. The following word is
still an error. Release from wave 052 stays.

Exit test: the four words read 1, 2, 3, and 4. The next word and
physical `0x04900000` stay unmapped.

### 054 — PI reset

A status write with bit 0 set clears the error bit. It does not clear
the interrupt. A write with bit 1 set still clears the interrupt.

Exit test: after a misaligned copy, the error bit is set and the
sentinel stays. Reset clears the error bit. After a finished copy,
reset leaves the interrupt set, and the clear write drops it.

### 055 — SRAM into RDRAM

A write-length aimed at SRAM copies those bytes into RDRAM and sets
the PI interrupt. The copy finishes before the write returns.

Exit test: eight SRAM bytes match the eight RDRAM bytes. The PI bit
is set.

### 056 — RDRAM into SRAM

A read-length aimed at SRAM copies RDRAM into the save. The ROM is
not the destination.

Exit test: eight RDRAM bytes match the eight SRAM bytes.

### 057 — ROM stays read-only

A read-length aimed at the cartridge ROM sets the error bit and
copies nothing. The ROM byte is unchanged.

Exit test: the error bit is set, the interrupt is clear, and the
sentinel stays `0x5E`.

### 058 — Version

A read of the version register returns `0x02020102`. A write leaves
that value and does not change pending.

Exit test: the read is `0x02020102` after the write. Pending is clear.

## Round 10 — words that do not recolor the fill

059 through 066 have landed. A color this round stores is not applied
unless the wave names a pixel.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 059 | `specs/059-rdp-nop` | 014 | No Op retires. The fill rectangle still matches. |
| 060 | `specs/060-sync-tile` | 019 | Sync Tile clears busy and does not set the DP bit. |
| 061 | `specs/061-fog` | 020 | Fog color is stored. The primitive rectangle stays red. |
| 062 | `specs/062-blend-reg` | 023 | Blend color is stored. The half blend stays. |
| 063 | `specs/063-key-gb` | 014 | The key green and blue word is stored. |
| 064 | `specs/064-key-r` | 063 | The key red word is stored. |
| 065 | `specs/065-convert` | 063 | The convert word is stored. |
| 066 | `specs/066-tlut` | 042 | Load TLUT paints index 0 red and index 1 green. |

### 059 — No Op

No Op paints no pixel and does not stop the run. The fill rectangle
after it still matches. The DP bit stays clear.

Exit test: the 64 red pixels match. The DP bit is clear.

### 060 — Sync Tile

Sync Tile clears busy and paints nothing. It does not set the DP bit.
The fill rectangle before it still matches.

Exit test: the red rectangle matches, busy is clear, and the DP bit
is clear.

### 061 — Fog color

Fog color stores three channels. This wave does not apply fog. The
primitive rectangle stays the wave 020 red.

Exit test: the channels are `0x11`, `0x22`, and `0x33`. The rectangle
is red.

### 062 — Blend color

Blend color stores three channels. The half blend from wave 023 is
unchanged.

Exit test: the channels are `0xAA`, `0xBB`, and `0xCC`. The blended
rectangle is still 123, 123, 0.

### 063 — Key green and blue

The key green and blue word is stored. The fill pixel stays red.

Exit test: the stored word matches. The first fill pixel is red.

### 064 — Key red

The key red word is stored. The fill pixel stays red.

Exit test: the stored word matches. The first fill pixel is red.

### 065 — Convert

The convert word is stored. The fill pixel stays red.

Exit test: the stored word matches. The first fill pixel is red.

### 066 — Load TLUT

Load TLUT copies 16-bit texels into the table. Index 0 is red and
index 1 is green. The wave 042 load path is unchanged.

Exit test: the two pixels are red and green.

## Round 11 — one texel, one pixel

067 through 071 have landed. A 16-bit texel from wave 028 is unchanged.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 067 | `specs/067-ia16` | 040 | A 16-bit intensity texel keeps its alpha. |
| 068 | `specs/068-ia8` | 067 | An 8-bit intensity-alpha texel splits the nibbles. |
| 069 | `specs/069-ia4` | 068 | A 4-bit intensity-alpha byte splits into two texels. |
| 070 | `specs/070-rgba32` | 028 | A 32-bit texel replaces the pixel. |
| 071 | `specs/071-yuv` | 028 | A YUV tile writes nothing and stops. |

### 067 — Intensity and alpha, 16 bits

The high byte is red, green, and blue. The low byte is alpha.

Exit test: `0x80FF` presents gray 128 with alpha 255. A second run
matches.

### 068 — Intensity and alpha, 8 bits

The high nibble is intensity and the low nibble is alpha. Each nibble
is repeated to eight bits.

Exit test: byte `0xF0` presents white with alpha 0.

### 069 — Intensity and alpha, 4 bits

The high nibble is the even texel. Three bits are intensity and the
low bit is alpha. Intensity 7 expands to 255.

Exit test: byte `0xF0` presents white with alpha 255, then black with
alpha 0.

### 070 — A 32-bit texel

Four bytes replace the pixel as red, green, blue, and alpha.

Exit test: bytes `0x11`, `0x22`, `0x33`, and `0x44` are that pixel.

### 071 — YUV

A YUV tile writes nothing and stops the run. The sentinel is unchanged.

Exit test: the sentinel stays `0x5E`.

## Round 12 — a vector moves through memory

072 through 083 have landed. Lane 0 is the first two data-memory bytes.
An opcode outside the list still stops the run.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 072 | `specs/072-lbv` | 012 | A byte load into the high half of lane 0. |
| 073 | `specs/073-lsv` | 012 | A half load into lane 0. |
| 074 | `specs/074-llv` | 012 | A long load into two lanes. |
| 075 | `specs/075-ldv` | 012 | A double load into four lanes. |
| 076 | `specs/076-lqv` | 012 | A quad load into eight lanes. |
| 077 | `specs/077-sqv` | 076 | A quad store of those lanes. |
| 078 | `specs/078-sbv` | 072 | A byte store of the high half. |
| 079 | `specs/079-ssv` | 073 | A half store of lane 0. |
| 080 | `specs/080-vnop` | 012 | A vector no-op leaves the lane. |
| 081 | `specs/081-mfc2` | 012 | A move from the vector sign-extends. |
| 082 | `specs/082-mtc2` | 012 | A move to the vector writes one lane. |
| 083 | `specs/083-cfc2` | 012 | Control flags pack and unpack one halfword. |

### 072 — Byte load

One data-memory byte lands in the high half of lane 0.

Exit test: byte `0xAB` leaves lane 0 as `0xAB00`.

### 073 — Half load

Two bytes land in lane 0.

Exit test: bytes `0x12 0x34` leave lane 0 as `0x1234`.

### 074 — Long load

Four bytes land in two lanes.

Exit test: the lanes are `0x1122` and `0x3344`.

### 075 — Double load

Eight bytes land in four lanes.

Exit test: lane 0 is `0x0102` and lane 3 is `0x0708`.

### 076 — Quad load

Sixteen bytes land in eight lanes. A second run matches.

Exit test: lane 0 is `0x0102` and lane 7 is `0x0F10`.

### 077 — Quad store

Eight lanes are stored as sixteen bytes.

Exit test: the first byte is `0x01` and the sixteenth is `0x10`.

### 078 — Byte store

The high half of lane 0 is stored.

Exit test: lane `0xAB00` writes `0xAB`.

### 079 — Half store

Lane 0 is stored as two bytes.

Exit test: lane `0x1234` writes `0x12` then `0x34`.

### 080 — Vector no-op

The no-op retires and leaves the lane. It does not stop the run.

Exit test: lane 0 stays `0x1111`.

### 081 — Move from the vector

The lane pair is sign-extended into the scalar register.

Exit test: lane `0xFF80` reads `0xFFFFFF80`.

### 082 — Move to the vector

The scalar half is written into one lane.

Exit test: `0x1234` is lane 0.

### 083 — Flags

One halfword packs the compare flags. The matching unpack sets the
first low bit and the first high bit.

Exit test: the packed word is `0x201`. The unpacked half sets those
two bits.

## Round 13 — a reciprocal, then a copy that wraps

084 through 091 have landed. The wave 011 sum still matches.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 084 | `specs/084-vrcp` | 012 | Reciprocal of one. |
| 085 | `specs/085-vrsq` | 084 | Reciprocal square root of one. |
| 086 | `specs/086-dma-gap` | 036 | A skipped DMA row leaves the gap. |
| 087 | `specs/087-dma-wrap` | 036 | A DMA row wraps inside data memory. |
| 088 | `specs/088-flash-read` | 017, 055 | Eight Flash bytes land in RDRAM. |
| 089 | `specs/089-flash-buf` | 088 | A Flash write fills the buffer and does not commit. |
| 090 | `specs/090-jalr` | 011 | The link is the instruction after the delay slot. |
| 091 | `specs/091-rsp-lh` | 011 | A signed half load sign-extends. |

### 084 — Reciprocal

One lane holds the reciprocal of one. The other lanes of that vector
are not the pin.

Exit test: the lane is `0xC000` and the divider output is `0x7FFF`.

### 085 — Reciprocal square root

One lane holds the reciprocal square root of one.

Exit test: the lane is `0xC000` and the divider output is `0x7FFF`.

### 086 — DMA gap

Two rows copied from data memory into RDRAM, with a gap between them,
leave the gap bytes unchanged.

Exit test: the gap is eight bytes of `0x5E`. The rows on either side
are `0x11` and `0x22`.

### 087 — DMA wrap

A 16-byte copy that starts at data-memory address `0xFF8` continues
at address 0.

Exit test: the byte at `0xFF8` is 1. The byte at 0 is 9. The byte at
7 is 16.

### 088 — Flash into RDRAM

A write-length aimed at Flash copies those bytes into RDRAM.

Exit test: eight Flash bytes match the eight RDRAM bytes.

### 089 — Flash buffer

A read-length aimed at Flash fills the page buffer. The committed
byte stays.

Exit test: the buffer starts with `0xA5`. The committed byte stays 1.

### 090 — Link

A jump-and-link writes the address after the delay slot. The delay
slot runs. The RSP halts on the break and is not stopped.

Exit test: the link register is 8 and the delay slot writes 7.

### 091 — Signed half

A signed half load sign-extends. The wave 011 misaligned word is
unchanged.

Exit test: bytes `FF 80` read as `0xFFFFFF80`.

## Round 14 — the completion can wait

092 through 094 have landed. A trace of the local Twintris image,
which is not a fixture, showed the PI interrupt taken inside the copy
routine. These waves move that interrupt out of the length write, let
a block load cross a line, and keep a list that ends early.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 092 | `specs/092-pi-wait` | 008 | Busy stays set for 256 retired instructions, then the PI interrupt is raised. |
| 093 | `specs/093-load-step` | 049 | Load Block steps to the next line, and a mask does not refuse the load. |
| 094 | `specs/094-list-tail` | 013 | Commands that fit still run when the list ends inside a later command. |

## Round 15 — the beam is already moving

095 has landed. A full field keeps Count near a hardware blank, and
the line is already halfway down when that field is first programmed.
A short fixture field stays at 32 instructions per line.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 095 | `specs/095-scanline` | 009 | 1488 instructions per full line, and the first full field starts at mid-screen. |

### 095 — Scanline

Vsync 525 and 625 take 1488 retired instructions per line. Vsync 32
and 0 stay at 32. The first store of 525 sets the current line to 262.
A second store of 525 does not move it. A store of 32 leaves the line
at 0.

Exit test: the four rates above, the mid-field line, and the wave 010
rectangle at 1127 retired instructions.

## Round 16 — a blank EEPROM still answers

096 has landed. The probe that starts with FF gets the 4K type, so
the serial lock is released. A read with no lent save returns FF.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 096 | `specs/096-eeprom-status` | 017 | FF-prefixed status answers 80 00 00, and a blank read returns FF. |

### 096 — EEPROM status

The byte FF skips one joybus byte. The following 01 03 00 command
answers 80 00 00. A block read of address 0 with no attached save
returns eight FF bytes and leaves the error bit clear.

Exit test: that status triple, the eight FF bytes, and the earlier
controller and EEPROM pins.

## Round 17 — the frame is on screen while the game runs

097 has landed. The command shows each blank as it is presented and
reads the keyboard as the controller. Closing the window stops the run.
The library still does not open a window.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 097 | `specs/097-live-window` | 010, 018 | Each blank is shown during the run. Held keys are the pad. Closing the window stops. |

### 097 — Live window

A host that refuses the second blank is called twice. The kept 8 by 8
frame is still red at the first pixel. A and D-up together are
`0x8800`. Stick up is `80` and stick left is `-80`. Opposite stick
keys cancel.

Exit test: two host calls, the red pixel, and that key map. The wave
010 rectangle still retires 1127 instructions. The test does not open
a window.

## Round 18 — the logo is on the glass

098 has landed. A depth triangle uses the machine's edge order and
paints. A window that was not given an instruction count keeps running.
The two-million default still applies to a run that only writes a file.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 098 | `specs/098-depth-tri` | 015, 097 | The low-half depth triangle paints the four texels. The window is not cut off after two blanks. |

### 098 — Depth triangle

The top of the triangle is the low half of the first word and the
bottom is the high half. The painted pixels are red, green, blue, and
white. A second run matches. The following byte stays `0x5E`.

A window run with no instruction count has no two-million cap. A file
run with no instruction count still stops at two million.

Exit test: those four texels, the second run, and the window budget.
The earlier one-cycle triangle still matches. The test does not open
a window.

## Round 19 — an absent cart window does not stop

099 through 101 have landed. OoT Europe stopped on a load from
`0xA6000000`. The absent disk-drive window already covered
`0x05000000`–`0x05FFFFFF`. This round names a CPU stop, widens the
absent cart domain, and records the OoT Europe probe frame. No
cartridge from `roms/` is a fixture.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 099 | `specs/099-stop-report` | 010 | A CPU stop names the PC on stderr, exits 1; window shows the same line. Budget exhaustion stays exit 0. |
| 100 | `specs/100-cart-dom2` | 002, 017 | Phys `0x06000000`–`0x07FFFFFF` with no SRAM/Flash attached: read 0, write ignore. `0x04900000` stays unmapped. |
| 101 | `specs/101-oot-probe` | 007, 100 | OoT Europe probe recipe (CIC 6105, PAL, 8 MiB). Not a fixture. After 100: 320×285 with nonzero pixels. |

### 099 — Stop report

When the CPU stops on a denied or unmapped access before the budget
ends, `ultra64 run` prints `ultra64: stopped at 0x……` and exits 1. A
window run shows that line. Exhausting the frame or instruction budget
without a stop still exits 0.

Exit test: the stop fixture prints `stopped at 0x80000404` and exits 1.
The wave 010 rectangle still matches.

### 100 — Absent cart domain

Physical `0x06000000` through `0x07FFFFFF` with no SRAM or Flash
attached reads as zero and ignores a write. The pin is "an absent cart
domain reads as zero". SRAM and Flash at `0x08000000` still match.
Physical `0x04900000` stays unmapped. The absent disk-drive window
still reads as zero.

Exit test: a word load from `0xA6000000` is 0 and does not stop. A
store there leaves a sentinel unchanged. Physical `0x04900000` still
errors.

### 101 — OoT probe

`roms/Legend of Zelda, The - Ocarina of Time (Europe) (En,Fr,De).z64`
is probed as CIC 6105, PAL, and 8 MiB. It is not a fixture. After wave
100, 500 blanks with a two-billion instruction budget present a
320 by 285 frame with 1183 nonzero pixels and exit 0. Round 20 is
scheduled from that probe, not from a stop PC.

Exit test: the probe recipe and the recorded frame size match the
contract. `zig build test` does not open `roms/`.

## Round 20 — more of the N is on the glass

102 through 104 have landed. OoT Europe paints a corrupted N logo.
A refused RDP command used to stop the CPU. Soft-refuse keeps the list
going. The logo remasure matches the 101 baseline (1183 nonzero;
first pixel unchanged), so logo fidelity is unchanged for Round 21.
No cartridge from `roms/` is a fixture.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 102 | `specs/102-soft-refuse` | 013, 094 | A refused RDP command writes none of its own pixels and does not stop the CPU; the list keeps going. |
| 103 | `specs/103-oot-logo` | 101, 102 | OoT Europe logo probe: baseline and post-102 metrics. Not a fixture. |
| 104 | `specs/104-logo-delta` | 103 | Pin from the 103 delta, or note unchanged logo fidelity for Round 21. |

### 102 — Soft refuse

A refused RDP command writes none of its own pixels. The list keeps
going. The CPU is not stopped. Full sync after a refuse still raises
the DP bit. Short and out-of-range lists still error.

Exit test: a refused command then the fill rectangle leaves the refuse
sentinel, presents the fill pin, raises DP, and does not stop. Wave
094 list-tail still matches.

### 103 — OoT logo

The same OoT Europe recipe as wave 101. The contract names the 101
baseline (320 by 285, 1183 nonzero, first nonzero at 91,91 with channels
206, 148, 0) and the post-102 remasure. After soft-refuse the remasure
matches that baseline exactly. `zig build test` does not open `roms/`.

### 104 — Logo delta

N logo metrics are unchanged after soft-refuse. The visual pin is N/A.
Wave 102's refuse-then-fill exit still matches. Round 21 starts from
boot guess (File-open was still hardcoding 6102 / 4 MiB / NTSC), then
RDP fidelity.

## Round 21 — boot guess, then more of the N

105 through 108 have landed. File-open used to boot every cartridge as
CIC 6102, 4 MiB, and NTSC. Soft-refuse left the N mottled because Load
Tile refused fractional corners and copied nothing. This round guesses
boot from the image, then loads those tiles and remasures the logo.

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 105 | `specs/105-boot-guess` | 007, 101 | Guess CIC, video, and RDRAM size from IPL3 CRC and country; File-open and unflagged run use it. |
| 106 | `specs/106-load-tile` | 015, 102 | Load Tile with fractional corners loads using integer s/t; does not refuse solely for low bits. |
| 107 | `specs/107-oot-n` | 103, 106 | OoT Europe N remasure after Load Tile. Not a fixture. |
| 108 | `specs/108-n-delta` | 107 | Pin from the 107 delta, or note unchanged N metrics for Round 22. |

### 105 — Boot guess

IPL3 CRC-32 selects the CIC. Country `P` (and the other PAL letters)
selects PAL. A known CIC selects 8 MiB; homebrew keeps 4 MiB. Explicit
`--cic` / `--memory` / `--video` override the guess. File-open no
longer hardcodes 6102 / 4 MiB / NTSC.

Exit test: CRC `0x98BC2C86` maps to 6105; country `P` maps to PAL;
unflagged OoT Europe does not stop at `0x80004014`. Wave 007 boot pins
still match. `zig build test` does not open `roms/`.

### 106 — Load Tile fractional corners

Load Tile corners are s10.5. A fractional part no longer refuses the
load. The copy uses the integer fields (`>> 2`). Soft-refuse still
keeps the list going for other refuses. Multi-row line/stride refuses
stay until evidence says otherwise.

Exit test: a Load Tile whose corners have low bits set copies the same
texels as the aligned command; a sentinel outside the tile stays.
Wave 015 intensity-alpha Load Tile still matches.

### 107 — OoT N

The same OoT Europe recipe as wave 103 (boot-guess supplies CIC, PAL,
8 MiB). The contract names the 103 baseline and the post-106 remasure.
`zig build test` does not open `roms/`.

### 108 — N delta

If Load Tile changes the logo metrics, a fixture pins that class.
If unchanged, ROADMAP notes N metrics unchanged and Round 22 starts
from the next RDP edge (line/stride, then combiner / filter).

### 109 — Load Block intensity-16

Load Block accepts an intensity-16 texture image and copies using the
image size even when the destination tile format differs.

Exit test: bytes `0xAB` `0xCD` land at the start of texture memory.

### 110 — OoT N

OoT Europe remasure after intensity-16 Load Block: 320×285, 1183
nonzero, first nonzero (91, 91) = (214, 165, 49). Unique colors 129.

### 111 — N delta

Nonzero count unchanged at 1183; first-pixel color class recorded in
the 110 contract. Round 23 starts from combiner / filter and Paper
Mario RDP edges (prim fill, multi-row CI4).

### 112 — Prim fill and multi-row CI4

Fill Rectangle with a non-environment combine still paints the
primitive color. Multi-row CI4 Load Tile loads as eight-bit and
samples as four-bit. Paper Mario speech-box backs and bubble tiles.

Exit test: non-environment combine fill is red; multi-row CI4 paints
palette 0 red and 1 green and keeps both TMEM rows.

## Round 24 — Excitebike 64 at full speed

113 through 116 have landed. Excitebike 64 (Europe) drew 5.4 pictures
a second in a race, and it draws 25 after this round. The race probe
is not a fixture. `zig build test` does not open a cartridge.

| Wave | Depends on | Delivers |
|------|------------|----------|
| 113 | 003, 004, 092 | A burst runs instructions that stay in RDRAM until the next timer or scanline, with the same result as single steps. |
| 114 | 012, 013 | The vector unit moves eight lanes together. The combiner word and the tile edges are decoded once, not for every pixel. |
| 115 | 016 | A sound buffer plays for as long as its samples last while a full field runs. |
| 116 | 007, 105 | CIC 6103 boot leaves the RSP memories the way its IPL3 does. |

### 113 — Burst

`Cpu.burst` runs up to a count of retired instructions. Instructions
that touch only registers and RDRAM run without polling a device. A
branch to itself over a no-op, and a loop that only counts one register
up to another, are stepped over with arithmetic. Count, Random, the
timer, and the interrupt land on the same instruction as single steps.

Exit test: two loops match single steps for six burst sizes and four
timer values, in registers, coprocessor 0, delay slot, and memory.

### 114 — Lanes

No result changes. Every earlier vector and RDP pin still matches.

### 115 — Paced audio

The first buffer starts at once and raises the interrupt. A second
waits, sets full, and raises the interrupt when it starts. A third is
dropped. Remaining length and busy are reported. A field shorter than
525 half-lines still finishes the copy at once, so wave 016 matches.

Exit test: 32 samples at period 1103 last 34016 instructions, and the
waiting buffer starts on the last one.

### 116 — 6103 RSP memory

Both RSP memories hold ones, and the first instruction word holds 6103.
Excitebike 64 checks the first word of each. When one is missing it
adds a delay loop to every picture and lengthens it by 100 turns each
time.

Exit test: a 6103 boot leaves those words, and a 6102 boot leaves zero.

### 092 — PI wait

The bytes of a successful copy are in place when the length write
returns. Busy is set and the interrupt is clear. After 256 retired
instructions, busy clears and the interrupt is raised. A misaligned
copy still sets the error bit at once and copies nothing. Reset still
clears the error bit and leaves an interrupt that has already been raised.

Exit test: the 32 copied bytes match while busy is set. After 255
retired steps the interrupt is still clear. The 256th raises it.

### 093 — Load step

Load Block adds `dxt` after each group of eight bytes. When that sum
passes `0x800`, the next group starts on the next tile line. A mask
on the tile does not refuse the load. A `dxt` of 0 still copies in one
straight run.

Exit test: eight 16-bit texels with `dxt` `0x800` and line size 2
place the second group 16 bytes later. The eight bytes between them
stay `0x5E`. The tile mask is 1.

### 094 — List tail

A list whose first command is cut short still writes nothing and
stops. A list that finishes one command and then ends inside a later
command keeps the finished command and does not stop. The end register
holds the address that was written.

Exit test: sync full followed by one word of a texture rectangle
raises the DP bit, records one command, and leaves the CPU running.
The current pointer is 16.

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
- A cartridge from `roms/` presenting its own frame. After eight
  blanks the local Twintris probe has acknowledged the video
  interrupt, a thread is waiting on a message queue, and the RSP
  instruction memory is still empty. 118 of 75840 pixels are nonzero.
  That probe is not a fixture.

## Active feature

Round 24. Waves 001 through 116 are implemented.
