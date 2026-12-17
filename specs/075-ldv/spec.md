# Feature Specification: Vector double load

**Feature Branch**: `075-ldv`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 075. A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector double load (Priority: P1)

A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A double load leaves lane 0 as 0x0102 and lane 3 as 0x0708.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
