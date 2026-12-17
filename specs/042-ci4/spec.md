# Feature Specification: Four-bit index

**Feature Branch**: `042-ci4`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 042. A 4-bit index and a 16-entry table."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Four-bit index (Priority: P1)

Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Index 0 is red and index 1 is green. Palette 1 makes the index 16, writes nothing, and stops.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
