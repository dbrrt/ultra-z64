# Feature Specification: Vector quad store

**Feature Branch**: `077-sqv`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 077. A quad store writes 0x01 at the first byte and 0x10 at the sixteenth."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector quad store (Priority: P1)

A quad store writes 0x01 at the first byte and 0x10 at the sixteenth.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A quad store writes 0x01 at the first byte and 0x10 at the sixteenth.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A quad store writes 0x01 at the first byte and 0x10 at the sixteenth.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A quad store writes 0x01 at the first byte and 0x10 at the sixteenth.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A quad store writes 0x01 at the first byte and 0x10 at the sixteenth.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
