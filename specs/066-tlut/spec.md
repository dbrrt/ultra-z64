# Feature Specification: Load TLUT

**Feature Branch**: `066-tlut`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 066. Load TLUT paints index 0 red and index 1 green."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Load TLUT (Priority: P1)

Load TLUT paints index 0 red and index 1 green.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Load TLUT paints index 0 red and index 1 green.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Load TLUT paints index 0 red and index 1 green.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Load TLUT paints index 0 red and index 1 green.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Load TLUT paints index 0 red and index 1 green.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
