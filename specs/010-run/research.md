# Research: Run

## Decision: One line costs 32 Counts

- **Decision**: Every 32 retired instructions, the current video line
  increments. When it reaches the vertical sync register, it wraps to
  0 and one blank completes. Present is sampled at that wrap, from the
  registers the program has set.
- **Rationale**: The constitution fixes Count at one per retired
  instruction through this wave. A fixed line cost keeps two runs
  identical. 32 is large enough for the fixture to store a scanline
  between increments and small enough that the test finishes quickly.
  It is not the board's 46.875 MHz timing.
- **Alternatives considered**: Sleeping until the next frame. That reads
  the wall clock and breaks principle II. Using 525 lines of hardware
  timing. The fixture would depend on a cycle table this round does
  not have.

## Decision: The fixture draws the rectangle itself

- **Decision**: The program, after boot, sets an 8 by 8, 16-bit frame
  at physical `0x00100000`, fills it with the red and green values from
  the video contract, sets vertical sync to 32, and waits until the
  current line wraps. It does not use DMA or the pad.
- **Rationale**: The exit of round 1 is a picture the CPU stored. DMA
  has its own pin in wave 008. Keeping the fixture off the pad means a
  default sample cannot change the pixels.
- **Alternatives considered**: A commercial game's first frame. That
  needs the RSP, the RDP, and a cartridge the tree cannot hold.

## Decision: PPM is the command's file

- **Decision**: The library returns width, height, and eight-bit
  pixels. The command writes a binary PPM (`P6`) with those colors and
  drops alpha. The pin includes the PPM header.
- **Rationale**: PPM is plain and comparable. The library stays free of
  paths.
- **Alternatives considered**: A PNG. That adds a compressor this
  repository would have to implement and pin.
