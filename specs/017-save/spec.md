# Feature Specification: Cartridge save

**Feature Branch**: `017-save`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 017. EEPROM, SRAM, and Flash. The caller names the kind, or the homebrew header byte selects it. The library borrows the save bytes and does not open a path. A write is visible to the matching read. An unknown kind changes nothing."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - EEPROM through joybus (Priority: P1)

A caller lends 512 bytes and names EEPROM. A joybus write of one
8-byte block stores those bytes. The matching joybus read returns
them, including the first byte. A second read returns the same byte.
Nothing is written to a file.

**Why this priority**: EEPROM is the save a joybus block can touch.
Until one byte survives a write and a read, the kind is not useful.

**Independent Test**: Write block 0 with its first byte `0xA5`, then
read block 0.

**Acceptance Scenarios**:

1. **Given** a 512-byte save named EEPROM, **When** joybus writes block 0 with first byte `0xA5`, **Then** a joybus read of block 0 returns `0xA5` in that byte and the other seven written bytes.
2. **Given** that same buffer, **When** a later read of block 0 runs, **Then** the first byte is still `0xA5`.
3. **Given** block 64, or a present controller command other than the EEPROM read and write, **When** that command runs, **Then** no save byte changes.

---

### User Story 2 - SRAM on the cartridge bus (Priority: P1)

A caller lends 32768 bytes and names SRAM. A store of one byte at the
start of the SRAM window reads back as that byte. The next byte is
unchanged. The same buffer attached again still holds the byte.

**Why this priority**: SRAM is the flat cartridge-bus save. The exit
test requires this byte as well as the EEPROM byte.

**Independent Test**: Store `0xA5` at the first SRAM byte and load it.

**Acceptance Scenarios**:

1. **Given** a 32768-byte save named SRAM, **When** `0xA5` is stored at the first byte, **Then** a load of that byte returns `0xA5` and the next byte is unchanged.
2. **Given** that buffer attached to a fresh machine, **When** the first byte is loaded, **Then** it is still `0xA5`.
3. **Given** no save attached, **When** that address is stored, **Then** the access is an error and no save byte exists to change.

---

### User Story 3 - Flash through a page program (Priority: P1)

A caller lends 131072 bytes and names Flash. A byte stored at the
start of the flash window enters the page buffer. Programming page 0,
then selecting read mode, makes that byte visible in the save. A
status read does not return the save byte.

**Why this priority**: Flash shares the cartridge window with SRAM and
is the third kind in the exit test. A direct store must not pretend
the chip is RAM.

**Independent Test**: Put `0xA5` in the page buffer, program page 0,
and read the first byte back.

**Acceptance Scenarios**:

1. **Given** a 131072-byte save named Flash, **When** the page buffer's first byte is `0xA5`, page 0 is programmed, and read mode is selected, **Then** a load of the first byte returns `0xA5`.
2. **Given** the byte after it was `0x11` in the caller's buffer and was never stored into the page buffer, **When** page 0 is programmed, **Then** that byte becomes the page buffer's byte, `0x00`.
3. **Given** status mode, **When** the first word is read, **Then** the value is `0x11118001` and the save bytes are unchanged.

---

### User Story 4 - An unknown kind changes nothing (Priority: P2)

The caller names the kind, or passes none and the homebrew header
byte selects it. A fourth kind is an error before any save byte
changes. A buffer whose length is not the kind's length is the same
kind of error. The previous fill picture still matches.

**Why this priority**: A wrong kind must not wipe a buffer the caller
still owns. The pictures already pinned must survive this wave.

**Independent Test**: Name kind `0x04` over a buffer of `0x11`, and
name SRAM with a buffer of the wrong length.

**Acceptance Scenarios**:

1. **Given** kind `0x04` and a buffer filled with `0x11`, **When** the caller attaches it, **Then** the attach is an error, every buffer byte is still `0x11`, and no save window is mapped.
2. **Given** kind `0x00` and a header byte `0x02`, **When** the caller attaches 32768 bytes, **Then** the save is SRAM.
3. **Given** the previous wave's fill list, the wave 003 pin, and a load of physical `0x04900000`, **When** this wave's tests run, **Then** those results still match.

---

### Edge Cases

- Kind `0x00` does not mean "no save". It means the header byte at offset `0x18` selects the kind. Header `0x00`, or a header shorter than that byte, is no save, and the caller's slice must be empty. Header or caller `0x01` is EEPROM, `0x02` is SRAM, and `0x03` is Flash. Any other value is the unknown kind.
- A named kind `0x01`, `0x02`, or `0x03` ignores the header byte. The lengths are 512, 32768, and 131072. Any other length is an error, and the slice is not written.
- The library borrows the slice. It does not open a path, allocate a save of its own, or read the wall clock. Attaching a save does not by itself advance the timer.
- EEPROM is 4 Kibit: 64 blocks of 8 bytes. Joybus command `0x04` reads one block. Command `0x05` writes one block and answers `0x00`. The send and receive lengths are 2 and 8 for a read, and 10 and 1 for a write. A block of 64 or a mismatched length sets the device-error bit and writes no save byte. A 16 Kibit EEPROM and a controller pak are outside this wave.
- The EEPROM commands are accepted when the attached kind is EEPROM, including on a channel whose controller is absent. When the kind is not EEPROM, command `0x04` or `0x05` keeps the behavior from the controller wave.
- SRAM is the 32768 bytes at physical `0x08000000`. A load or store is 1, 2, 4, or 8 bytes, naturally aligned, big-endian. A store is visible to a later load. An address outside that window stays unmapped.
- Flash uses the 131072 bytes at physical `0x08000000`. A word store at `0x08010000` is a command. Every other store in the window writes the 128-byte page buffer at the low 7 bits of the offset, and does not change the save. The commands are read mode `0xF0000000`, status mode `0xE1000000`, set page `0xA5000000` plus a 16-bit page, and program `0xB4000000`. Any other command changes nothing. Page program copies the whole page buffer. A page that does not fit copies nothing. Status mode reads `0x11118001` from the first word and 0 from every other address. Read mode is the mode after attach.
- SRAM and Flash are not attached together. EEPROM does not map `0x08000000`. With no save attached, that address stays an error.
- Parallel-interface DMA to the save window is outside this wave. The misaligned first-block quirk stays unscheduled.
- The previous fill rectangle still matches. No fixture file is a commercial save.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A joybus write of EEPROM block 0 MUST store the eight bytes, and the matching read MUST return them. The first byte of the pinned block is `0xA5`. A later read MUST return that same byte.
- **FR-002**: A store of one byte at the start of SRAM MUST read back as that byte. A later attach of the same buffer MUST still return it. The following byte MUST stay unchanged.
- **FR-003**: A Flash page program of page 0 MUST make the page buffer visible to a read in read mode. The pinned first byte is `0xA5`. A status read MUST return `0x11118001` and MUST NOT change the save.
- **FR-004**: Kind `0x04`, a header byte other than `0x00` through `0x03`, or a slice of the wrong length MUST fail before any save byte changes. Kind `0x00` MUST follow the header byte.
- **FR-005**: The previous fill picture MUST still match. The wave 003 pin MUST still match. Physical `0x04900000` MUST still be an error. The library MUST NOT open a path and MUST NOT read the wall clock.

### Key Entities

- **Save selection**: The kind byte the caller names, or the header byte when the caller names none.
- **Save bytes**: The slice the caller lends. Its length is the kind's length. An error leaves it unchanged.
- **EEPROM block**: Eight bytes addressed by a block number from 0 to 63.
- **SRAM window**: The 32768 bytes at the cartridge-bus save address.
- **Flash page**: A 128-byte buffer, a page number, and a mode of read or status.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: EEPROM block 0 reads back with first byte `0xA5` after the joybus write. A second read matches.
- **SC-002**: The first SRAM byte reads back as `0xA5`. The next byte is unchanged. A fresh attach of the same buffer still returns `0xA5`.
- **SC-003**: After programming Flash page 0, the first byte reads back as `0xA5`. The status word is `0x11118001`.
- **SC-004**: Kind `0x04` leaves every buffer byte unchanged. The previous 8 by 8 fill is still 64 red pixels. Physical `0x04900000` is still an error.

## Assumptions

- One kind is attached at a time. The caller passes the bytes. The command does not grow a path for save files in this wave.
- EEPROM is the 512-byte part. Flash programming is the four commands above, not a full chip erase sequence.
- "The cartridge bus" for SRAM and Flash is a load or store at physical `0x08000000`. Joybus is the EEPROM path.
