# Feature Specification: Modulate

**Feature Branch**: `045-modulate`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 045. One channel of the texel times the primitive color."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Modulate (Priority: P1)

Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Red 255 times primitive 128, shifted right by 8, presents 123 after the 16-bit expansion. The other channels stay 0.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
