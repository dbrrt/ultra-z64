# Feature Specification: Vector quad load

**Feature Branch**: `076-lqv`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 076. A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector quad load (Priority: P1)

A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A quad load leaves lane 0 as 0x0102 and lane 7 as 0x0F10. A second run matches.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
