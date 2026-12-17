# Research: Cartridge save

## Decision: Kind 0 follows the header byte

**Rationale**: The roadmap lets the caller name the kind, or lets one
homebrew header byte name it. Offset `0x18` is the first byte after the
check field and is not printed by the header command, so the existing
header pin stays put. Caller `0x00` reads that byte. Caller `0x01`,
`0x02`, and `0x03` are EEPROM, SRAM, and Flash and ignore the header.
Any other caller or header value fails before the slice is written.

**Alternatives considered**: A new printed header field would change
the wave 001 pin. Guessing the kind from the game code would be a
database this repository does not have.

## Decision: EEPROM is the 512-byte joybus part

**Rationale**: The exit test is one byte, and the joybus page defines
a 4 Kibit part as 64 blocks of 8 bytes. Command `0x04` reads a block.
Command `0x05` writes a block and answers `0x00`. A block number of 64,
or a send or receive length other than the pair the command requires,
sets the device-error bit and writes nothing. The commands run when
the attached kind is EEPROM, so an absent controller channel can still
carry them. When the kind is not EEPROM, those command bytes keep the
controller-wave result.

**Alternatives considered**: A 2048-byte part would need commands
`0x05` and `0x06`, which collide with the 4 Kibit write. A controller
pak uses different commands and is not one of the three kinds.

## Decision: SRAM is a flat window, and Flash is a page

**Rationale**: The SRAM page is a 32 KiB RAM at physical `0x08000000`.
A store is visible to a load, big-endian, at the widths the bus
already accepts. The Flash page is not that RAM. Stores other than a
word at `0x08010000` fill a 128-byte page buffer. The word commands
are read mode `0xF0000000`, status mode `0xE1000000`, set page
`0xA5000000` with the page in the low 16 bits, and program
`0xB4000000`. Program copies the whole buffer or, when the page does
not fit, copies nothing. Status mode returns `0x11118001` for a read
of the first word. The two kinds share the window and are not attached
together. Parallel-interface DMA to the window stays as it is.

**Alternatives considered**: Treating Flash as RAM would make the byte
read back without a program, and would contradict the flash page.
Implementing erase, the silicon-id sequence, and DMA in this wave
would pass the exit test without being what the pin measures.

## Decision: Attach is explicit

**Rationale**: The caller owns the bytes. Init does not read the
header and does not invent a buffer. Until attach, `0x08000000` stays
unmapped. A failed attach leaves the previous attachment and the
slice untouched.

**Alternatives considered**: Mapping the window at init would fault
the caller's missing slice or would hide an unmapped address behind a
zero fill. The constitution forbids that fill.
