# Feature Specification: Alpha compare

**Feature Branch**: `046-alpha`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 046. Alpha compare leaves a clear pixel unchanged."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Alpha compare (Priority: P1)

A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A texel with the alpha bit clear leaves green. A texel with the bit set presents red with alpha. Compare stays off for the wave 028 row.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
