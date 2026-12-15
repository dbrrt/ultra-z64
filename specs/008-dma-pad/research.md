# Research: DMA and controllers

## Decision: Length is the register plus one

- **Decision**: The moved count is `(value & 0x00FFFFFF) + 1`. PI
  write-length copies into RDRAM. PI read-length copies out of RDRAM.
- **Rationale**: The n64brew PI page defines those directions and the
  minus-one encoding.
- **Alternatives considered**: Treating the register as a raw count.
  A program written to the hardware would move one byte too few.

## Decision: Reject the unscheduled alignment quirk

- **Decision**: RDRAM address bits 2:0 must be zero. Cartridge address
  bit 0 must be zero. Otherwise the transfer errors and copies nothing.
- **Rationale**: The real first-block path is a separate, easy-to-get
  wrong specification. Principle III favors an error over a partial
  approximation.
- **Alternatives considered**: Implementing the 128-byte buffer now.
  That belongs in its own wave, with its own pins.

## Decision: PIF ROM reads as zero

- **Decision**: Physical `0x1FC00000`–`0x1FC007BF` reads as zero. Writes
  there error. The 64 bytes at `0x1FC007C0` are ordinary RAM until the
  run byte is processed.
- **Rationale**: n64brew says the boot ROM is locked after startup and
  reads as zero. Returning zero is that specified behavior, and it does
  not require the bytes.
- **Alternatives considered**: An error on PIF ROM reads. Software that
  probes the lock would stop instead of seeing the lock.

## Decision: Libultra button order

- **Decision**: The 16 button bits are, from bit 15 through bit 0: A, B,
  Z, Start, D-up, D-down, D-left, D-right, 0, 0, L, R, C-up, C-down,
  C-left, C-right. Bits 7 and 6 read as zero.
- **Rationale**: This is the order SDK programs test. The stick is a
  signed byte, zero at center.
- **Alternatives considered**: A different bit order with a translation
  table at the edge. The pin would then disagree with a program that
  masks `0x8000` for A.
