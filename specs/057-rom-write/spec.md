# Feature Specification: ROM write

**Feature Branch**: `057-rom-write`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 057. A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - ROM write (Priority: P1)

A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A write aimed at the ROM sets the error bit, copies nothing, and leaves the sentinel 0x5E.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
