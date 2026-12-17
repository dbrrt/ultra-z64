# Feature Specification: Sync tile

**Feature Branch**: `060-sync-tile`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 060. Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sync tile (Priority: P1)

Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sync Tile after the fill leaves the red rectangle, clears busy, and does not set the DP bit.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
