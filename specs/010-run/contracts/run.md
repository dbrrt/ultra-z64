# Contract: Run

## Call

The caller passes the boot arguments, the controller sample, and at
least one of: a blank count, an instruction budget. The call returns
the last frame presented at a vertical wrap, or an empty frame when the
instruction budget hit first.

## Line clock

32 retired instructions equal one video line. The current line
increments, and when it reaches the vertical sync register it becomes
0 and the blank count increments. Present runs at that moment.

The fixture writes vertical sync 32, so one blank is 1024 retired
instructions. That is enough for the program to program the video
registers and store 64 pixels before the first wrap. The test's budget
is one blank, with an instruction cap of 10,000 so a broken wait cannot
hang the test. A correct fixture hits the blank first.

## Fixture program

Built in the test as a cartridge of at least `0x1000` bytes plus the
program. Header entry `0x80000400`. Homebrew identity. 4 MiB. NTSC.

The program:

1. Sets the video registers to the 8 by 8 identity frame in the video
   contract, with origin `0x00100000` and vertical sync 32.
2. Stores the red row and the green rows at that origin.
3. Spins until the current line register has wrapped to 0 after having
   been non-zero.

The presented frame is 8 by 8. Pixel (0, 0) is red 255, green 0, blue
0. Every pixel on rows 1 through 7 is red 0, green 255, blue 0. Alpha
is not part of the PPM.

## Command

```text
ultra64 run FILE --frames 1 --out FRAME.ppm
```

`--frames` is the blank count. `--instructions` is the cap and defaults
to 2,000,000 for the command only. The library default is not a hidden
budget: the command passes 2,000,000 explicitly. A real cartridge can
spend more than 10,000 instructions clearing memory before it sets the
vertical sync register, and the first blank never arrives under the
smaller cap. `--cic` defaults to
`homebrew`. `--memory` is `4` or `8`, default `4`. `--video` is `ntsc`,
`pal`, or `mpal`, default `ntsc`.

The PPM starts:

```text
P6
8 8
255
```

then 192 bytes of red and green as above, row-major, no alpha. Exit 0.
A missing file or a rejected image exits 1 with one `ultra64:` line.

## Determinism

Two library calls with equal arguments return equal pixels and equal
retired counts. The command test compares the PPM bytes.
