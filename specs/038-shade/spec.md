# Feature Specification: Constant shade

**Feature Branch**: `038-shade`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 038. A one-cycle triangle with one constant shade color."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Constant shade (Priority: P1)

A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A shaded triangle with zero slopes paints red on its covered pixels. The next pixel stays green. A nonzero vertical slope writes nothing and stops.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
