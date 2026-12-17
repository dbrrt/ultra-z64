# Feature Specification: Vector root

**Feature Branch**: `085-vrsq`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 085. Reciprocal square root of one is lane 0x7FF0."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector root (Priority: P1)

Reciprocal square root of one is lane 0x7FF0.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Reciprocal square root of one is lane 0x7FF0.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Reciprocal square root of one is lane 0x7FF0.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Reciprocal square root of one is lane 0x7FF0.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Reciprocal square root of one is lane 0x7FF0.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
