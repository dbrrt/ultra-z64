# Feature Specification: DMA busy

**Feature Branch**: `036-dma-busy`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 036. After a finished RSP copy, busy and full read 0, and a second copy matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - DMA busy (Priority: P1)

A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A copy into instruction memory finishes inside the length write. The second word replaces the first. Busy and full are 0. The RSP stays halted.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
