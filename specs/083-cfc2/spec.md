# Feature Specification: Vector flags

**Feature Branch**: `083-cfc2`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 083. Packed control flags read 0x201. The unpacked half sets the first low and high compare bits."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector flags (Priority: P1)

Packed control flags read 0x201. The unpacked half sets the first low and high compare bits.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Packed control flags read 0x201. The unpacked half sets the first low and high compare bits.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Packed control flags read 0x201. The unpacked half sets the first low and high compare bits.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Packed control flags read 0x201. The unpacked half sets the first low and high compare bits.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Packed control flags read 0x201. The unpacked half sets the first low and high compare bits.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
