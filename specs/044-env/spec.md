# Feature Specification: Environment color

**Feature Branch**: `044-env`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 044. Environment color replaces the pixel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Environment color (Priority: P1)

Environment green presents the 8 by 8 green rectangle. The primitive rectangle, with no combiner word, stays red.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Environment green presents the 8 by 8 green rectangle. The primitive rectangle, with no combiner word, stays red.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Environment green presents the 8 by 8 green rectangle. The primitive rectangle, with no combiner word, stays red.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Environment green presents the 8 by 8 green rectangle. The primitive rectangle, with no combiner word, stays red.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Environment green presents the 8 by 8 green rectangle. The primitive rectangle, with no combiner word, stays red.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
