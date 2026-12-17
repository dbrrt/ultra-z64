# Feature Specification: Load intensity

**Feature Branch**: `049-load-i8`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 049. Load Block of intensity bytes."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Load intensity (Priority: P1)

Four bytes land at the start of texture memory. A load that does not fit writes none of them.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Four bytes land at the start of texture memory. A load that does not fit writes none of them.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Four bytes land at the start of texture memory. A load that does not fit writes none of them.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Four bytes land at the start of texture memory. A load that does not fit writes none of them.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Four bytes land at the start of texture memory. A load that does not fit writes none of them.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
