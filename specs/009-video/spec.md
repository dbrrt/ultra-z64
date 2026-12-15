# Feature Specification: Video

**Feature Branch**: `009-video`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 009. Present a 16-bit or 32-bit frame from RDRAM. A matching video line raises one interrupt. Other scales and pixel sizes error. The unknown address from wave 002 still errors."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Present a pattern the CPU stored (Priority: P1)

A program stores an 8 by 8 pattern in RDRAM and sets the video
registers. The presented pixels match that pattern, expanded to
eight-bit channels.

**Why this priority**: This is the first picture the player can show.

**Independent Test**: Store the pattern, set the registers in the
contract, and compare the presented pixels.

**Acceptance Scenarios**:

1. **Given** an 8 by 8, 16-bit pattern and the identity scale, **When** the caller asks for the frame, **Then** the 64 pixels match the saved expansion.
2. **Given** the same size in 32-bit pixels, **When** the caller asks for the frame, **Then** each pixel's red, green, blue, and alpha match the bytes in memory.

---

### User Story 2 - Take one video interrupt (Priority: P1)

The line register equals the interrupt line. The video bit sets in the
interrupt register. With the mask and the CPU interrupt enable set, the
handler runs once.

**Why this priority**: Software waits on this interrupt to draw the next
frame.

**Independent Test**: Write the interrupt line, write the current line
to the same value, and count handler entries.

**Acceptance Scenarios**:

1. **Given** the video mask set and interrupts enabled, **When** the current line matches the interrupt line, **Then** the handler runs once and the video bit is set.
2. **Given** the video mask clear, **When** the lines match, **Then** the bit sets and the handler does not run.

---

### User Story 3 - Reject a mode this wave does not present (Priority: P2)

A scale other than the identity value, or a pixel size other than
blank, 16-bit, or 32-bit, is an error. No partial picture is returned.

**Why this priority**: A guessed resample would pin the wrong pixels.

**Independent Test**: Ask for a frame with a non-identity vertical scale.

**Acceptance Scenarios**:

1. **Given** a vertical scale other than the identity value, **When** the caller asks for the frame, **Then** the result is an error and no pixels are returned.
2. **Given** the DAC turned off, **When** the caller asks for the frame, **Then** the frame is empty and the call succeeds.

---

### Edge Cases

- Width is the width register. Height is half the distance between the vertical end and start fields.
- Origin is a physical RDRAM address. A frame that would read past RDRAM is an error.
- Gamma, dedither, and interlace do not change pixels in this wave.
- Writing the current-line register clears the video interrupt bit.
- The wave 002 unknown address still errors.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The presented width MUST be the width register. The presented height MUST be half the difference of the vertical end and start, using the fields in the contract.
- **FR-002**: Pixel size 2 MUST expand 16-bit pixels to eight-bit channels by repeating the top bits. Pixel size 3 MUST read red, green, blue, and alpha in that byte order.
- **FR-003**: Pixel size 0 MUST succeed with an empty frame. Any other pixel size MUST be an error.
- **FR-004**: A scale other than the identity values in the contract MUST be an error and MUST return no pixels.
- **FR-005**: When the current line equals the interrupt line, the video interrupt bit MUST set. The mask write MUST use the paired set and clear bits in the contract.
- **FR-006**: If that mask bit, the CPU's external interrupt mask, and the master enable are set, and no exception level is active, the CPU MUST take an interrupt.
- **FR-007**: Physical `0x04900000` MUST still be an error.

### Key Entities

- **Frame**: Width, height, and eight-bit pixels.
- **Video registers**: Control, origin, width, interrupt line, current line, and the vertical range.
- **Interrupt bit**: The video bit in the MIPS interface.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The 8 by 8, 16-bit fixture expands to the saved 64 pixels.
- **SC-002**: One interrupt is taken when the lines match and the mask is set, and none is taken when the mask is clear.
- **SC-003**: A non-identity scale returns an error and zero pixels.
- **SC-004**: Physical `0x04900000` is still an error.

## Assumptions

- The line counter does not advance by itself in this wave. A test writes it. Wave 010 advances it.
- Identity scale means one source pixel becomes one presented pixel. Resampling waits for its own specification.
- The CPU's external interrupt line for the RCP is the bit the contract names, distinct from the timer bit.
