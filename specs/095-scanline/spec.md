# Feature Specification: Scanline

**Feature Branch**: `095-scanline`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Wave 095. A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Scanline (Priority: P1)

A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** a full field takes 1488 retired instructions per line, and the first store of that field starts halfway down.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A full field takes 1488 retired instructions per line, and the first store of that field starts halfway down.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
