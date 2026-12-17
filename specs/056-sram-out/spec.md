# Feature Specification: SRAM write

**Feature Branch**: `056-sram-out`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 056. Eight RDRAM bytes land in SRAM."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - SRAM write (Priority: P1)

Eight RDRAM bytes land in SRAM.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Eight RDRAM bytes land in SRAM.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Eight RDRAM bytes land in SRAM.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Eight RDRAM bytes land in SRAM.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Eight RDRAM bytes land in SRAM.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
