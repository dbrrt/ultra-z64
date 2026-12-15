# Research: Cartridge image

## Decision: Three layouts, and everything else is big-endian

- **Decision**: The first word `0x80371240` is big-endian. `0x37804012`
  is restored by swapping each 16-bit unit. `0x40123780` is restored by
  reversing each 32-bit word. Any other first word is left as big-endian.
- **Rationale**: n64brew's ROM header page says the common first word is
  a bus configuration, and an emulator should accept any first four
  bytes as a plain big-endian image. The two swapped layouts are the
  historical dump orders, and they are recognized only by those exact
  first words.
- **Alternatives considered**: Requiring `0x80371240` and rejecting every
  other image. That refuses legal homebrew. Trusting the file extension.
  Extensions do not match the bytes often enough to be the rule.

## Decision: Report the check bytes, do not verify them

- **Decision**: Offsets `0x10` through `0x17` are eight raw bytes on the
  header. This wave does not run the IPL3 check algorithm.
- **Rationale**: The algorithm depends on the CIC identity, which the
  boot wave names. Verifying here would reject a homebrew fixture that
  has zeroes in that field.
- **Alternatives considered**: Always running the 6102 algorithm. That
  fails 6103, 6105, and 6106 images, and it fails homebrew.

## Decision: Default limit 64 MiB

- **Decision**: The library refuses an image larger than the caller's
  limit. The command uses 64 MiB when the caller does not pass one.
- **Rationale**: The largest cartridge this player aims to accept is
  64 MiB. The limit is the caller's, which keeps principle II.
- **Alternatives considered**: No limit. A mistaken path could force an
  unbounded read.

## Decision: Fixture is 64 bytes written in the test

- **Decision**: The test builds the three layouts in memory from a
  64-byte big-endian header. No file in the repository is a commercial
  ROM. The command test writes the bytes to a temporary file and deletes
  it.
- **Rationale**: Principle IV. The header fields are still pinned.
- **Alternatives considered**: Checking in a commercial header. That
  copies part of a game into the tree.
