# Feature Specification: Load step

**Feature Branch**: `093-load-step`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 093. Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Load step (Priority: P1)

Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Eight 16-bit texels with dxt 0x800 and line size 2 place the second group 16 bytes later. The bytes between them stay 0x5E. The tile mask is 1.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
