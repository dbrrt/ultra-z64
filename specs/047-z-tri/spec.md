# Feature Specification: Triangle depth

**Feature Branch**: `047-z-tri`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 047. A triangle writes depth and loses to a nearer rectangle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Triangle depth (Priority: P1)

The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The flat shaded triangle at depth 1 stays red when a rectangle at depth 2 follows. A rectangle at depth 0 replaces it with green.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
