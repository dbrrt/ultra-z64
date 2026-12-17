# Feature Specification: MI version

**Feature Branch**: `058-mi-ver`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 058. The version word reads 0x02020102. A write leaves that read and leaves pending clear."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - MI version (Priority: P1)

The version word reads 0x02020102. A write leaves that read and leaves pending clear.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The version word reads 0x02020102. A write leaves that read and leaves pending clear.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The version word reads 0x02020102. A write leaves that read and leaves pending clear.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The version word reads 0x02020102. A write leaves that read and leaves pending clear.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The version word reads 0x02020102. A write leaves that read and leaves pending clear.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
