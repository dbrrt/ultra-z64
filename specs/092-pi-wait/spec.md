# Feature Specification: PI wait

**Feature Branch**: `092-pi-wait`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 092. A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - PI wait (Priority: P1)

A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A successful copy leaves busy set. After 256 retired instructions the interrupt is raised. The 32 copied bytes match before that.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
