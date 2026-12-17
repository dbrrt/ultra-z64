# Feature Specification: Fog color

**Feature Branch**: `061-fog`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 061. Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fog color (Priority: P1)

Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Fog color 0x11, 0x22, 0x33 is stored. The primitive rectangle stays red.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
