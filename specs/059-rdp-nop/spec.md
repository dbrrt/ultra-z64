# Feature Specification: RDP no-op

**Feature Branch**: `059-rdp-nop`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 059. A no-op then the fill rectangle matches, and the DP bit stays clear."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - RDP no-op (Priority: P1)

A no-op then the fill rectangle matches, and the DP bit stays clear.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A no-op then the fill rectangle matches, and the DP bit stays clear.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A no-op then the fill rectangle matches, and the DP bit stays clear.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A no-op then the fill rectangle matches, and the DP bit stays clear.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A no-op then the fill rectangle matches, and the DP bit stays clear.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
