# Feature Specification: Video latch

**Feature Branch**: `031-vi-latch`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 031. The video interrupt stays set until the current-line register is written. That write does not move the beam."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Hold the interrupt (Priority: P1)

The current line reaches the interrupt line. The video bit sets. The
line then moves on, and the bit is still set. A write to the
current-line register clears the bit and leaves the line where it was.

**Why this priority**: A handler that runs longer than one line has to
be able to read the interrupt. Clearing it on the next line hides it.
Moving the beam on that write keeps the picture from ever reaching
vertical sync.

**Independent Test**: Match line 2, advance to line 3, then write the current-line register.

**Acceptance Scenarios**:

1. **Given** interrupt line 2 and current line 2, **When** the line is published, **Then** the video bit and Cause bit 10 are set.
2. **Given** that bit, **When** the current line becomes 3, **Then** the bit stays set.
3. **Given** that bit, **When** the current-line register is written, **Then** the bit clears and the line is still 3.

---

### Edge Cases

- The written value is ignored. The run loop is what moves the line.
- The wave 010 rectangle still matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A matching line MUST set the video bit, and the bit MUST stay set when the line moves on.
- **FR-002**: A write of the current-line register MUST clear the video bit and MUST NOT change the line.
- **FR-003**: The wave 010 rectangle MUST still match.

### Key Entities

- **Video bit**: MI pending bit 3.
- **Current line**: The beam position the run loop advances.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Line 3 still reports the video bit after a match at line 2.
- **SC-002**: The clearing write leaves the line at 3.
- **SC-003**: The wave 010 rectangle still matches.

## Assumptions

- The mask and the CPU interrupt enable are already specified. This wave changes only how long the video bit stays set, and what a write of the line register does to the beam.
