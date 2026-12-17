# Feature Specification: Vector byte load

**Feature Branch**: `072-lbv`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 072. A byte load leaves lane 0 as 0xAB00."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector byte load (Priority: P1)

A byte load leaves lane 0 as 0xAB00.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A byte load leaves lane 0 as 0xAB00.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A byte load leaves lane 0 as 0xAB00.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A byte load leaves lane 0 as 0xAB00.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A byte load leaves lane 0 as 0xAB00.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
