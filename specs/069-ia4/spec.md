# Feature Specification: Intensity alpha 4

**Feature Branch**: `069-ia4`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 069. Byte 0xF0 presents white with alpha 255, then black with alpha 0."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Intensity alpha 4 (Priority: P1)

Byte 0xF0 presents white with alpha 255, then black with alpha 0.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Byte 0xF0 presents white with alpha 255, then black with alpha 0.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Byte 0xF0 presents white with alpha 255, then black with alpha 0.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Byte 0xF0 presents white with alpha 255, then black with alpha 0.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Byte 0xF0 presents white with alpha 255, then black with alpha 0.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
