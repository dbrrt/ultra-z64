# Feature Specification: Depth triangle

**Feature Branch**: `098-depth-tri`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Wave 098. A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Depth triangle (Priority: P1)

A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** a depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A depth triangle whose top is in the low half paints the same texels, and a window run is not cut off after two blanks.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used. The library test does not open a window.
