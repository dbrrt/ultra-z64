# Feature Specification: SRAM read

**Feature Branch**: `055-sram-in`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 055. Eight SRAM bytes land in RDRAM and the PI interrupt bit is set."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - SRAM read (Priority: P1)

Eight SRAM bytes land in RDRAM and the PI interrupt bit is set.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Eight SRAM bytes land in RDRAM and the PI interrupt bit is set.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Eight SRAM bytes land in RDRAM and the PI interrupt bit is set.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Eight SRAM bytes land in RDRAM and the PI interrupt bit is set.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Eight SRAM bytes land in RDRAM and the PI interrupt bit is set.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
