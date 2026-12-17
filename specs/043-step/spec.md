# Feature Specification: Wider step

**Feature Branch**: `043-step`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 043. A texture rectangle whose horizontal step skips a texel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Wider step (Priority: P1)

A step of 0x2000 paints red, then blue, from the four texels. A step of 0x3000 writes nothing and stops. The one-texel step still matches.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A step of 0x2000 paints red, then blue, from the four texels. A step of 0x3000 writes nothing and stops. The one-texel step still matches.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A step of 0x2000 paints red, then blue, from the four texels. A step of 0x3000 writes nothing and stops. The one-texel step still matches.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A step of 0x2000 paints red, then blue, from the four texels. A step of 0x3000 writes nothing and stops. The one-texel step still matches.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A step of 0x2000 paints red, then blue, from the four texels. A step of 0x3000 writes nothing and stops. The one-texel step still matches.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
