# Feature Specification: Vector byte store

**Feature Branch**: `078-sbv`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 078. A byte store writes 0xAB."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector byte store (Priority: P1)

A byte store writes 0xAB.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A byte store writes 0xAB.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A byte store writes 0xAB.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A byte store writes 0xAB.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A byte store writes 0xAB.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
