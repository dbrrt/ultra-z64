# Feature Specification: Move from vector

**Feature Branch**: `081-mfc2`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 081. A move from the vector sign-extends 0xFF80 to 0xFFFFFF80."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Move from vector (Priority: P1)

A move from the vector sign-extends 0xFF80 to 0xFFFFFF80.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A move from the vector sign-extends 0xFF80 to 0xFFFFFF80.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A move from the vector sign-extends 0xFF80 to 0xFFFFFF80.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A move from the vector sign-extends 0xFF80 to 0xFFFFFF80.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A move from the vector sign-extends 0xFF80 to 0xFFFFFF80.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
