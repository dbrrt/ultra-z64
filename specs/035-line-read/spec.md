# Feature Specification: Line read

**Feature Branch**: `035-line-read`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 035. A read of the current line is the beam, after a clearing write."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Line read (Priority: P1)

The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The beam is 3. A read of the current-line register returns 3. The write that clears the video bit leaves the next read at 3.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
