# Feature Specification: Flash buffer

**Feature Branch**: `089-flash-buf`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 089. A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Flash buffer (Priority: P1)

A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A Flash write fills the buffer with 0xA5 and leaves the committed byte at 1.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
