# Feature Specification: Key red

**Feature Branch**: `064-key-r`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 064. The key red word reads back. The fill pixel stays red."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Key red (Priority: P1)

The key red word reads back. The fill pixel stays red.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The key red word reads back. The fill pixel stays red.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The key red word reads back. The fill pixel stays red.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The key red word reads back. The fill pixel stays red.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The key red word reads back. The fill pixel stays red.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
