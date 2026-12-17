# Feature Specification: Pending read

**Feature Branch**: `033-pending-read`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 033. A read of the pending register still returns the video bit after the line moves."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read the bit after the line moves (Priority: P1)

The video bit is set at line 2. The line becomes 3. A read of the
pending register still has bit 3 set. The clearing write then drops it.

**Why this priority**: The retrace handler reads this register after
saving registers. The line has moved by then. A read that returns 0
makes the handler ignore the retrace.

**Independent Test**: Publish line 2, move to line 3, read the pending register.

**Acceptance Scenarios**:

1. **Given** interrupt line 2 and current line 3, **When** the pending register is read, **Then** bit 3 is set.
2. **Given** that bit, **When** the current-line register is written, **Then** the bit is clear and the line is still 3.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: After the line moves off the interrupt line, a read of the pending register MUST still return the video bit.
- **FR-002**: The write of the current-line register MUST clear that bit and MUST NOT change the line.

### Key Entities

- **Pending register**: The read at physical `0x04300008`.
- **Video bit**: Bit 3.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The read at line 3 has bit 3 set.
- **SC-002**: The clearing write leaves the line at 3 and the bit clear.

## Assumptions

- The mask is set, so Cause bit 10 follows the video bit, as wave 031 pinned.
