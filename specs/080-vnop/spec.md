# Feature Specification: Vector no-op

**Feature Branch**: `080-vnop`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 080. A vector no-op leaves lane 0 as 0x1111."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector no-op (Priority: P1)

A vector no-op leaves lane 0 as 0x1111.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A vector no-op leaves lane 0 as 0x1111.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A vector no-op leaves lane 0 as 0x1111.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A vector no-op leaves lane 0 as 0x1111.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A vector no-op leaves lane 0 as 0x1111.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
