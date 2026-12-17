# Feature Specification: PI reset

**Feature Branch**: `054-pi-reset`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 054. A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - PI reset (Priority: P1)

A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A reset write clears the error bit and leaves the interrupt set. A clear write then drops the interrupt.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
