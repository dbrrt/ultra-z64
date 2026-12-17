# Feature Specification: Blend color

**Feature Branch**: `062-blend-reg`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 062. Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Blend color (Priority: P1)

Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Blend color 0xAA, 0xBB, 0xCC is stored. The half blend stays 123, 123, 0.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
