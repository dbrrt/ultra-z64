# Feature Specification: Cartridge image

**Feature Branch**: `001-cartridge`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 001. The package exists. A caller hands over a cartridge image. Three byte orders of one image yield the same header. An image shorter than 64 bytes is an error. ultra64 header prints the pinned fields. The library does not open a path."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read a cartridge header (Priority: P1)

A person has a cartridge image and wants the title, the entry point, the
game code, and the other header fields. They pass the bytes, or they
point the `ultra64 header` command at a file. The reported fields are
the same for a big-endian image, a pair-swapped image, and a
word-swapped image of the same cartridge.

**Why this priority**: Every later wave starts from a restored image and
these fields.

**Independent Test**: Pass the three layouts of the fixture and compare
the fields to the saved list. Run `ultra64 header` on the big-endian
file and compare the printed lines.

**Acceptance Scenarios**:

1. **Given** a big-endian image whose first bytes are `80 37 12 40`, **When** the caller asks for the header, **Then** the title, entry, clock, check bytes, game code, and version match the saved fields.
2. **Given** the same image with each pair of bytes swapped, so the first bytes are `37 80 40 12`, **When** the caller asks for the header, **Then** the fields match the big-endian result.
3. **Given** the same image with each group of four bytes reversed, so the first bytes are `40 12 37 80`, **When** the caller asks for the header, **Then** the fields match the big-endian result.
4. **Given** a big-endian file, **When** the person runs `ultra64 header` on that path, **Then** the printed lines match the saved text.

---

### User Story 2 - Accept a homebrew image that does not use the common first word (Priority: P2)

A homebrew author set the first four bytes to a bus configuration other
than the common word. The image is still big-endian. The header is read
from those bytes as they stand.

**Why this priority**: The common first word is a bus setting, not a
magic number. Rejecting every other value would refuse a legal image.

**Independent Test**: Pass a 64-byte image whose first byte is `0x81`.

**Acceptance Scenarios**:

1. **Given** a 64-byte big-endian image whose first word is not one of the three known orders, **When** the caller asks for the header, **Then** the fields are read from the bytes as given.

---

### User Story 3 - Reject an image that cannot hold a header (Priority: P1)

A caller passes a truncated file, or a swapped layout whose length is
not a whole number of swapped units. The result is an error and no
header.

**Why this priority**: A restored header must be the header that was
stored, not a guess at the missing bytes.

**Independent Test**: Pass 63 bytes, a pair-swapped image of odd length,
and a word-swapped image whose length is not a multiple of four.

**Acceptance Scenarios**:

1. **Given** an image of 63 bytes, **When** the caller asks for the header, **Then** the result is an error.
2. **Given** a pair-swapped image whose length is odd, **When** the caller asks for the header, **Then** the result is an error.
3. **Given** a word-swapped image whose length is not a multiple of four, **When** the caller asks for the header, **Then** the result is an error.

---

### Edge Cases

- A title shorter than 20 bytes is padded by the bytes that are present, including spaces and zeroes. The report is 20 bytes either way.
- The check field is eight bytes. This wave reports them and does not decide whether they are a valid check.
- An image of exactly 64 bytes has a header and an empty game body.
- The command prints to standard output and prints one error line to standard error when the file cannot be read or the image is rejected.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The caller MUST be able to pass cartridge bytes and receive the header fields of the restored image.
- **FR-002**: The first word MUST select the layout: `80 37 12 40` kept as big-endian, `37 80 40 12` restored by swapping each pair of bytes, `40 12 37 80` restored by reversing each group of four. Any other first word MUST be read as big-endian.
- **FR-003**: An image shorter than 64 bytes after restoration MUST be an error. A pair-swapped image of odd length MUST be an error. A word-swapped image whose length is not a multiple of four MUST be an error.
- **FR-004**: The header MUST report the four bus bytes, the clock word, the entry word, the SDK word, the eight check bytes, the 20-byte title, the four-character game code, and the version byte, at the offsets in the contract.
- **FR-005**: `ultra64 header` MUST print the pinned lines for the fixture and MUST be the only command this wave accepts. Any other command MUST fail with a non-zero status.
- **FR-006**: The library MUST NOT open a path. The command is the part that reads a file.
- **FR-007**: An image larger than the caller's limit MUST be an error. The default limit is 64 MiB.

### Key Entities

- **Cartridge image**: The caller's bytes, restored to big-endian order, at least 64 bytes, at most the caller's limit.
- **Header**: The first 64 bytes of the restored image, split into the fields in the contract.
- **Layout**: Big-endian, pair-swapped, or word-swapped, chosen from the first word.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The three layouts of the fixture produce one header, and all nine reported fields match the saved values.
- **SC-002**: `ultra64 header` on the fixture matches the saved text exactly, including line breaks.
- **SC-003**: A 63-byte image, an odd pair-swapped image, and a word-swapped image whose length is not a multiple of four each fail, and none of them yields a title.
- **SC-004**: A 64-byte image whose first byte is not `0x80` still yields a 20-byte title taken from those bytes.

## Assumptions

- The person running the command has a local image. This wave does not download one.
- The eight check bytes are reported, not verified. Verification belongs to the boot wave, and only for a chip the caller names.
- The advanced homebrew bytes at offsets `0x34` through `0x3A` are not interpreted in this wave. They remain reserved bytes inside the 64-byte header and are not printed.
- Game code is four bytes at offset `0x3B`, printed as four characters. A byte that is not a printable ASCII character is printed as a two-digit hex escape in the command output, and the raw byte remains available to the caller.
