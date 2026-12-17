# Feature Specification: Four-bit intensity

**Feature Branch**: `041-i4`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 041. A 4-bit intensity texel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Four-bit intensity (Priority: P1)

The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The byte 0xF0 presents white, then black. The high nibble is the even texel. Each nibble abcd expands to abcdabcd.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
