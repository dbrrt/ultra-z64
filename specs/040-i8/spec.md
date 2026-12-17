# Feature Specification: Eight-bit intensity

**Feature Branch**: `040-i8`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 040. An 8-bit intensity texel expands to a gray pixel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Eight-bit intensity (Priority: P1)

Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Bytes 0, 128, and 255 present as those grays with alpha 0 on a 32-bit image.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
