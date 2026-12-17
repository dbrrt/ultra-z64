# Feature Specification: RSP partial word

**Feature Branch**: `027-rsp-partial`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 027. LWL, LWR, SWL, and SWR merge a partial word in data memory."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Assemble a word (Priority: P1)

Two partial loads assemble one word from data memory. A second run
matches. The load result is available to the next instruction.

**Why this priority**: A program that reads an unaligned command word
stops until these loads retire.

**Independent Test**: Load the pinned bytes with LWL and then LWR.

**Acceptance Scenarios**:

1. **Given** the bytes `AA 11 22 33 44 BB`, **When** LWL reads address 1 and LWR reads address 4, **Then** the register is `0x11223344`.
2. **Given** the same bytes, **When** the two loads run again, **Then** the register matches.

---

### User Story 2 - Leave the other bytes (Priority: P1)

A partial store writes only the bytes it covers. The other bytes of
that word stay. The byte just past the word stays. The wave 011
misaligned load still reads `0x22334455`.

**Why this priority**: A partial store that rewrites the whole word
would corrupt the neighboring command.

**Independent Test**: SWL into a word and read the uncovered byte.

**Acceptance Scenarios**:

1. **Given** the word `0x01020304` and the register `0xAABBCCDD`, **When** SWL writes address 1, **Then** the bytes are `01 AA BB CC`.
2. **Given** the next byte is `0x55`, **When** that store retires, **Then** the next byte is still `0x55`.
3. **Given** the wave 011 misaligned load, **When** it runs, **Then** the register is `0x22334455`.

---

### Edge Cases

- The address is the low 12 bits of data memory. It may be misaligned, and it wraps inside the 4 KiB.
- LWL, LWR, SWL, and SWR are the only new encodings. An ordinary word load is unchanged.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: LWL and LWR MUST merge into the destination and leave the bytes they do not cover unchanged.
- **FR-002**: SWL and SWR MUST write only the bytes they cover.
- **FR-003**: The result of a partial load MUST be available to the next instruction.
- **FR-004**: A second run MUST match. The wave 011 misaligned load MUST still read `0x22334455`.

### Key Entities

- **Partial load**: A merge of memory into the register, big-endian, from the addressed byte toward one end of the aligned word.
- **Partial store**: The same merge in the other direction.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The two loads assemble `0x11223344`.
- **SC-002**: The partial store leaves the byte `0x01` and the following byte `0x55`.
- **SC-003**: The wave 011 misaligned load still reads `0x22334455`.

## Assumptions

- The merge is the big-endian one the integer core already uses for a 32-bit partial word.
- Data memory wraps at 4 KiB before the word is aligned.
