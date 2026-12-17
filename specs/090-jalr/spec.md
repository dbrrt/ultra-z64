# Feature Specification: RSP link

**Feature Branch**: `090-jalr`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 090. The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - RSP link (Priority: P1)

The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The link register is 8 and the delay slot writes 7. The RSP is halted and not stopped.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
