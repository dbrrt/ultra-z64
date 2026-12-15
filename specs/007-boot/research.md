# Research: Boot

## Decision: The caller names the chip

- **Decision**: Boot takes an identity argument. It does not hash the
  boot stub and it does not contain a hash table.
- **Rationale**: A hash table of Nintendo boot stubs is a list of
  identifiers for bytes the repository is not allowed to hold. The exit
  test does not need detection. The caller, and later the command, can
  pass 6102 or homebrew.
- **Alternatives considered**: Shipping six boot stubs. Forbidden by
  principle IV. Guessing 6102 for every image. That mis-sets the 6103
  and 6106 entry points.

## Decision: Entry adjustments from the CIC table

- **Decision**: 6103 and 5101 subtract `0x100000`. 6106 subtracts
  `0x200000`. 7102 jumps to `0x80000480`. 6101, 6102, 6105, and homebrew
  use the header word. 5101 is not a named identity in this wave.
- **Rationale**: n64brew's CIC-NUS page records those entry rules.
  Homebrew has no chip and uses the header, which is how the fixture is
  written.
- **Alternatives considered**: Always using the header word. Paper
  Mario's stored entry would be wrong by 1 MiB.

## Decision: Seeds and video standard

- **Decision**: The seed register is `0x3F` for 6101, 6102, 7102, and
  homebrew; `0x78` for 6103; `0x91` for 6105; `0x85` for 6106. Video
  standard is the caller's, default NTSC.
- **Rationale**: n64brew's PIF-NUS page lists those IPL3 seeds. The
  region letter is not a hardware input to the video standard. IPL2
  passes the console's standard in a register.
- **Alternatives considered**: Deriving NTSC or PAL from the
  destination code. The same image can be booted either way on a
  flash cart, and principle II wants the caller to say which.

## Decision: Boot info at physical `0x300`

- **Decision**: Write the seven words libultra reads there, then set
  the integer registers the contract lists, then set the program
  counter. Do not jump through `0xA4000040`.
- **Rationale**: That structure is what a booted game actually reads.
  Executing a stub would require the bytes principle IV excludes.
- **Alternatives considered**: Leaving the boot-info words zero and
  hoping the game rewrites them. The SDK reads them first.
