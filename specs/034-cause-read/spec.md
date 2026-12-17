# Feature Specification: Cause read

**Feature Branch**: `034-cause-read`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 034. The handler's read of Cause still has the RCP bit set."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Cause read (Priority: P1)

A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A video interrupt is taken. The first instruction of the handler reads Cause. Bit 10 is set and the exception code is 0. Clearing the video bit clears bit 10. The beam stays at 2.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
