# Feature Specification: RSP texture rectangle

**Feature Branch**: `030-rsp-tex`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 030. A fixture RSP program paints the one-cycle texture rectangle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Present the four texels (Priority: P1)

A program written for this wave, not a commercial microcode, uses one
multiply, one likely branch, and one partial store. It builds the
one-cycle texture rectangle, starts the display processor, and breaks.
After 1215 retired instructions and one blank, the presented row is
the wave 028 rectangle. A second run matches.

**Why this priority**: This is the frame the RSP can produce with the
scalar encodings this round retired. Until it matches, those encodings
have not drawn.

**Independent Test**: Launch the fixture image for one blank and read the first row.

**Acceptance Scenarios**:

1. **Given** the fixture image, **When** one blank is reached, **Then** 1215 instructions have retired and the first four pixels are red, green, blue, and white.
2. **Given** the same image, **When** it is launched again, **Then** the retired count and the pixels match.
3. **Given** that program, **When** it runs, **Then** it does not draw a triangle.

---

### User Story 2 - Keep the earlier pins (Priority: P1)

The program uses only instructions and commands earlier waves retire.
The wave 024 red rectangle still matches.

**Why this priority**: A new opcode or a changed fill pin would make the row unreproducible.

**Independent Test**: Run the wave 024 fixture after this wave's test.

**Acceptance Scenarios**:

1. **Given** the wave 024 image, **When** one blank is reached, **Then** 1127 instructions have retired and all 64 pixels are red.
2. **Given** the RSP program, **When** its words are listed, **Then** it contains one multiply, one likely branch, and one partial store, and the list is the wave 028 rectangle.

---

### Edge Cases

- The partial store writes the high half of the mode word. The low half is zeros.
- The four texels live in the fixture image. They are not a commercial texture.
- The list is read from RSP data memory. Source select is set before the end write.
- The list is 64 bytes. The start address is 0 and the end address is 64.
- Physical `0x04900000` is still an error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The RSP program MUST multiply, take a likely branch, store part of a word, build the one-cycle texture rectangle, start the display processor, and break.
- **FR-002**: After 1215 retired instructions and one blank, the first four pixels MUST be red, green, blue, and white. The fifth pixel MUST be clear. A second run MUST match.
- **FR-003**: The program MUST NOT draw a triangle. The wave 024 pin MUST still match. Only instructions and commands from earlier waves MAY be used.

### Key Entities

- **RSP texture program**: The scalar words that perform the multiply, the likely branch, and the partial store, then start the display processor.
- **Presented row**: The four texels of the wave 028 rectangle after one blank.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: One blank retires 1215 instructions and presents red, green, blue, white, then clear.
- **SC-002**: A second run retires 1215 instructions and presents the same pixels.
- **SC-003**: The list contains no triangle. The wave 024 pin still matches.

## Assumptions

- The program is built by the test. It is not a commercial display list or microcode.
- The blank is produced by the same run that starts the RSP. The paint finishes before that blank.
