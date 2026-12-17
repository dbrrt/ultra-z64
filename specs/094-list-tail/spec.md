# Feature Specification: List tail

**Feature Branch**: `094-list-tail`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 094. Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - List tail (Priority: P1)

Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sync full followed by one word of a texture rectangle raises the DP bit, records one command, and leaves the CPU running.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
