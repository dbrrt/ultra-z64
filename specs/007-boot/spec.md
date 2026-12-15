# Feature Specification: Boot

**Feature Branch**: `007-boot`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 007. High-level cold boot. The caller names the chip. The game is copied and the boot-info words and registers match the pin. No boot ROM is in the tree. A 6103 entry loses 0x100000."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Boot a homebrew cartridge (Priority: P1)

A caller passes a cartridge image and the homebrew identity. The player
copies the game into RDRAM, sets the program counter to the header
entry, and writes the boot-info words a program reads at the start of
memory.

**Why this priority**: This is the first moment a cartridge is a
machine rather than a header.

**Independent Test**: Boot the fixture and compare the program counter,
the boot-info words, the five boot registers, and the first copied word.

**Acceptance Scenarios**:

1. **Given** the homebrew fixture and the homebrew identity, **When** the caller boots, **Then** the program counter is the header entry and the first word of the game at that physical address matches the image at offset `0x1000`.
2. **Given** that boot, **When** the caller reads physical `0x300`, **Then** the seven boot-info words match the contract for NTSC, a cartridge, and 4 MiB.

---

### User Story 2 - Apply the chip's entry adjustment (Priority: P1)

A caller names chip 6103 or 6106. The program counter is the header
entry minus the adjustment that chip's boot applies. The image itself
is not executed as boot code.

**Why this priority**: Those cartridges store an entry that is not the
address they jump to.

**Independent Test**: The same header entry under 6102, 6103, and 6106.

**Acceptance Scenarios**:

1. **Given** header entry `0x80125C00` and chip 6103, **When** the caller boots, **Then** the program counter is `0x80025C00`.
2. **Given** header entry `0x80200000` and chip 6106, **When** the caller boots, **Then** the program counter is `0x80000000`.
3. **Given** the same entry and chip 6102, **When** the caller boots, **Then** the program counter is the header entry.

---

### User Story 3 - Choose the video standard explicitly (Priority: P2)

The video standard is NTSC unless the caller says PAL or MPAL. A region
letter in the game code does not change it.

**Why this priority**: Two runs of the same bytes must be the same
machine. A guessed region would break that.

**Independent Test**: Boot one image with no standard and with PAL.

**Acceptance Scenarios**:

1. **Given** no standard argument, **When** the caller boots, **Then** the boot-info video word is NTSC.
2. **Given** PAL, **When** the caller boots an image whose region letter is a North American code, **Then** the boot-info video word is PAL.

---

### Edge Cases

- The copy is at most 1 MiB, and it stops at the end of the image or the end of RDRAM.
- An image shorter than `0x1000` bytes fails the boot. The header wave still accepts a 64-byte image.
- An unknown chip name fails the boot and copies nothing.
- Chip 7102 uses program counter `0x80000480` and ignores the header entry.
- Every integer register except the five boot registers and the stack pointer is zero.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Boot MUST accept the identities 6101, 6102, 6103, 6105, 6106, 7102, and homebrew. Any other identity MUST fail before a copy.
- **FR-002**: Boot MUST copy from image offset `0x1000` to the physical address of the adjusted entry, up to 1 MiB, without passing the end of the image or of RDRAM.
- **FR-003**: The entry adjustment MUST be: 6103 subtracts `0x100000`, 6106 subtracts `0x200000`, 7102 uses `0x80000480`, and 6101, 6102, 6105, and homebrew use the header word.
- **FR-004**: Physical `0x300` MUST receive the seven boot-info words in the contract.
- **FR-005**: The stack pointer, the five boot registers, Status, and Config MUST match the contract. Every other integer register MUST be zero. Count and Compare MUST be zero.
- **FR-006**: The video standard MUST default to NTSC and MUST ignore the region letter unless the caller passes PAL or MPAL.
- **FR-007**: The repository MUST NOT gain a boot ROM or a commercial image as part of this wave. The fixture is bytes the test writes.

### Key Entities

- **Identity**: The chip the caller names, or homebrew.
- **Boot info**: Seven words at physical `0x300`.
- **Copy**: The game bytes placed at the entry's physical address.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The homebrew fixture boots with the header entry as the program counter and the first copied word equal to the image at offset `0x1000`.
- **SC-002**: Chips 6103 and 6106 produce the two adjusted program counters in the acceptance scenarios, and 6102 does not adjust.
- **SC-003**: A default boot reports NTSC, and a PAL boot reports PAL even when the region letter says otherwise.
- **SC-004**: The test tree contains no commercial cartridge and no boot ROM.

## Assumptions

- This wave does not execute the bytes at image offset `0x40`. Those bytes are the boot stub the real machine would run, and principle IV keeps that execution out.
- Detecting the chip from the boot stub's bytes is not required for the exit test. The caller names the chip. A later amendment may add a hash table; it must not check the stub bytes into the repository.
- The CIC 6105 runtime challenge is unscheduled. Boot still accepts the 6105 identity and sets its seed.
- RDRAM chip registers are not programmed. The memory-size word is how software sees 4 or 8 MiB.
