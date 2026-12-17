# Feature Specification: RSP frame

**Feature Branch**: `024-rsp-frame`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 024. A fixture RSP program builds the fill-rectangle list, starts the display processor, and breaks. The CPU run presents that frame. No triangle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Present the red rectangle (Priority: P1)

A program written for this wave, not a commercial microcode, stores the
fill-rectangle list and starts the display processor, then breaks. The
main processor copies that program, clears halt, and waits. After 1127
retired instructions and one blank, the presented frame is the 8 by 8
red rectangle. A second run of the same bytes matches.

**Why this priority**: This is the frame the RSP can produce with the
instructions already retired. Until it matches, the two processors have
not drawn together.

**Independent Test**: Launch the fixture image for one blank and read
the 64 pixels.

**Acceptance Scenarios**:

1. **Given** the fixture image, **When** one blank is reached, **Then** 1127 instructions have retired and all 64 pixels are `(255, 0, 0, 0)`.
2. **Given** the same image, **When** it is launched again, **Then** the retired count and the 64 pixels match the first run.
3. **Given** that program, **When** it runs, **Then** it does not draw a triangle.

---

### User Story 2 - Keep the earlier pins (Priority: P1)

The program uses only instructions and commands earlier waves retire.
The wave 003 register pin still matches.

**Why this priority**: A new opcode or a changed integer pin would make
the frame unreproducible.

**Independent Test**: Run the wave 003 fixture after this wave's test.

**Acceptance Scenarios**:

1. **Given** the wave 003 fixture, **When** its test runs, **Then** the registers and the memory word still match.
2. **Given** the RSP program, **When** its words are listed, **Then** each one is a scalar instruction from the scalar wave, and each display command is a fill command from the rectangle wave.

---

### Edge Cases

- The list is the fill mode, the scissor, the 16-bit image at `0x1000`, the red fill color, and the 8 by 8 rectangle. It is built in RSP data memory. The display processor reads it from there.
- The list is 40 bytes. The start address is 0 and the end address is 40. Source select is set before the end write.
- The main processor writes the program into instruction memory before it clears halt. Clearing halt is status value 1.
- The presented frame is 8 by 8, 16-bit, origin `0x1000`. One blank is the vertical period after the vertical sync register is 32.
- The retired count is 1127. The budget is larger than that, so the blank is what stops the run.
- No triangle opcode is in the list. No commercial microcode is in the tree.
- Physical `0x04900000` is still an error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The RSP program MUST build the fill-rectangle list, start the display processor, and break. The main processor MUST copy that program and clear halt.
- **FR-002**: After 1127 retired instructions and one blank, the presented frame MUST be 64 pixels of `(255, 0, 0, 0)`. A second run MUST match.
- **FR-003**: The program MUST NOT draw a triangle. The wave 003 pin MUST still match. Only instructions and fill commands from earlier waves MAY be used.

### Key Entities

- **RSP frame program**: The scalar words that store the list, start the display processor, and break.
- **Presented frame**: The 8 by 8 red rectangle after one blank.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: One blank retires 1127 instructions and presents 64 red pixels.
- **SC-002**: A second run retires 1127 instructions and presents the same pixels.
- **SC-003**: The list contains no triangle. The wave 003 pin still matches.

## Assumptions

- The program is built by the test. It is not a commercial display list or microcode.
- The blank is produced by the same run that starts the RSP. The paint finishes before that blank.
