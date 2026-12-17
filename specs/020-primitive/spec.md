# Feature Specification: Primitive color

**Feature Branch**: `020-primitive`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 020. A one-cycle rectangle in primitive color, with no texture, matches the red fill. A triangle writes no pixel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Paint the red rectangle (Priority: P1)

One-cycle mode, a primitive color of red, and the same rectangle as
the fill pin present 64 red pixels `(255, 0, 0, 0)`. No texel is read.

**Why this priority**: This is the rectangle later waves blend and
depth-test. Until it matches the fill, those waves have no picture.

**Independent Test**: Present the 8 by 8 rectangle from primitive red.

**Acceptance Scenarios**:

1. **Given** one-cycle mode, primitive red, and the fill pin's rectangle, **When** the frame is presented, **Then** all 64 pixels are `(255, 0, 0, 0)`.
2. **Given** that list, **When** it runs, **Then** no texture memory is read and a sentinel byte past the rectangle is unchanged.

---

### User Story 2 - Leave a pixel outside, and skip a triangle (Priority: P1)

A one-cycle rectangle of green covers one pixel. A pixel outside it
stays red. A one-cycle triangle with no texture writes no pixel.

**Why this priority**: A rectangle that paints the whole image would
hide a missed scissor. A triangle is still out of this wave.

**Independent Test**: Paint green on the first pixel only, and run a
non-textured triangle.

**Acceptance Scenarios**:

1. **Given** the red rectangle, **When** a green rectangle covers only the first pixel, **Then** that pixel is `(0, 255, 0, 0)` and the next pixel is still red.
2. **Given** primitive red and a one-cycle triangle with no texture, **When** the list runs, **Then** the color image is unchanged.

---

### Edge Cases

- One-cycle mode is cycle type 0. Two-cycle mode still writes no rectangle.
- Primitive color is command `0x3A`. Red is `0x3A000000FF0000FF`. Green is `0x3A00000000FF00FF`. The top 5 bits of each channel are stored, and the alpha bit is 0, so red presents as the fill pin.
- The rectangle is command `0x36`, the same shape as the fill pin: `0x3601C01C00000000`. The one-pixel rectangle is `0x3600000000000000`.
- A one-cycle rectangle with no primitive color writes nothing and does not stop the run.
- A triangle still writes no pixel. This wave does not sample a texel.
- The fill rectangle and the copy rectangle still match.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A one-cycle rectangle of primitive red MUST present the same 64 pixels as the fill pin, `(255, 0, 0, 0)`.
- **FR-002**: A one-pixel green rectangle MUST change that pixel to `(0, 255, 0, 0)` and MUST leave the next pixel unchanged.
- **FR-003**: A one-cycle triangle with no texture MUST write no pixel. The fill and copy rectangles MUST still match.

### Key Entities

- **Primitive color**: The red, green, and blue channels a one-cycle rectangle writes. No texture.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 64 pixels are red `(255, 0, 0, 0)`.
- **SC-002**: After the green pixel, the next pixel is still red. The triangle's sentinel byte is unchanged.

## Assumptions

- The combiner is the primitive color alone. No shade, no texel, and no blend in this wave.
- The color image is 16-bit, as in the fill pin.
