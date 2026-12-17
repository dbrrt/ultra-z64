# Feature Specification: Intensity alpha 16

**Feature Branch**: `067-ia16`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 067. A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Intensity alpha 16 (Priority: P1)

A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A 16-bit intensity texel of 0x80FF presents gray 128 with alpha 255. A second run matches.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
