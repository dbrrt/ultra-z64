# Feature Specification: Interpolated edge

**Feature Branch**: `039-lerp`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 039. One edge interpolates two colors."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Interpolated edge (Priority: P1)

Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Red starts at 255 and steps by -127. The presented pixels are 255, 132, and 0. The next pixel stays green.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
