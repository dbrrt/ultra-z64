# Feature Specification: Textured Triangles

**Feature Branch**: `015-rdp-texture`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 015. One one-cycle textured triangle, nearest 16-bit texels, no perspective and no depth."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Present one textured triangle (Priority: P1)

A caller loads a 2 by 2, 16-bit image with the tile load the previous
wave already accepts, then draws one triangle in one-cycle mode. The
presented pixels are the nearest texels. A pixel outside the triangle
is unchanged. A second run of the same bytes presents the same pixels.

**Why this priority**: Fill and copy rectangles already paint. This is
the first triangle that paints.

**Independent Test**: Place red, green, blue, and white texels on one
triangle and present an 8-wide frame two rows high.

**Acceptance Scenarios**:

1. **Given** texels `0xF800`, `0x07C0` on the first row and `0x003E`, `0xFFFF` on the second, and one triangle covering pixels `(0, 0)`, `(1, 0)`, `(0, 1)`, and `(1, 1)`, **When** the frame is presented, **Then** those pixels are red, green, blue, and white as the video wave expands those texels, and pixels `(2, 0)` and `(2, 1)` are unchanged.
2. **Given** a byte just past the 8 by 8 color image, **When** the triangle is read, **Then** that byte is unchanged.
3. **Given** a second run with the same bytes, **When** it finishes, **Then** the presented pixels match the first run.

---

### User Story 2 - Keep the previous pictures (Priority: P1)

A fill rectangle and a copy rectangle still present the pixels the
previous wave pinned. A triangle with no texture, a triangle with
depth, a shaded triangle, and a rectangle in one-cycle or two-cycle
mode still change no pixel and do not stop the run.

**Why this priority**: A wrong triangle must not replace the pictures
already pinned.

**Independent Test**: Present the previous 8 by 8 red fill and the
previous four-texel copy, and read one non-textured triangle beside a
fill.

**Acceptance Scenarios**:

1. **Given** the previous wave's fill list, **When** it is read, **Then** all 64 pixels are still red and the byte past the image is unchanged.
2. **Given** the previous wave's copy list, **When** it is read, **Then** the four texels and the flipped 2 by 2 still match.
3. **Given** a non-textured triangle or a textured triangle that also carries depth, **When** it is read after a color image is set, **Then** no pixel changes and the run continues.

---

### User Story 3 - Refuse a triangle this wave cannot sample (Priority: P2)

A one-cycle textured triangle that would need a fraction on an edge, a
negative texel, perspective, a palette lookup, alpha compare, or more
than 64 covered pixels writes none of its pixels and stops the run. The
wave 012 vector sum still matches.

**Why this priority**: A partial write would pin the wrong pixels. This
wave promised one triangle, not a general rasterizer.

**Independent Test**: Read one triangle whose edge has a nonzero
fraction, and one triangle that covers 65 pixels.

**Acceptance Scenarios**:

1. **Given** the textured triangle with a nonzero fraction on an edge, **When** it is read, **Then** no color-image byte changes and the run stops.
2. **Given** a one-cycle textured triangle covering 65 pixels, **When** it is read, **Then** no color-image byte changes and the run stops.
3. **Given** the wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum, **When** this wave's tests run, **Then** those results still match. Physical `0x04900000` is still an error.

---

### Edge Cases

- Only one-cycle mode paints a triangle, and only when the command is textured, unshaded, and has no depth. Copy, fill, and two-cycle modes leave that triangle unpainted and do not stop the run.
- No color image has been set, or the scissor is still empty: the triangle writes no pixel and the run continues.
- A color image that is not 16-bit RGBA, a tile that clamps, mirrors, shifts, uses a palette, or a mode bit for perspective, a palette lookup, or alpha compare: the triangle writes nothing and the run stops.
- The top row is included. The bottom row is not. Above the middle edge the minor edge is the middle edge; at and below it the minor edge is the lower edge. A pixel's x runs from the left edge up to but not including the right edge, and the scissor then keeps the same pixels it kept for rectangles.
- An edge coordinate whose low fraction is nonzero writes nothing and stops the run. The texture coordinate's own fraction selects the nearest lower texel and does not stop the run.
- A negative texel index, a texel past texture memory, or a covered pixel past main memory writes nothing and stops the run.
- A triangle that would cover more than 64 pixels inside the scissor writes nothing and stops the run.
- The two trailing texture words are stored and do not change the texel.
- The previous wave's trace, fill, and copy rules are unchanged. Reading a list does not advance the timer.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: In one-cycle mode, one textured triangle with no shade and no depth MUST write the nearest 16-bit texel into each covered pixel of a 16-bit RGBA color image. A load earlier in the same list MUST be visible. A pixel outside the triangle MUST stay unchanged. The write MUST finish before the end-address write returns.
- **FR-002**: Coverage MUST follow the edges in the edge cases, then the scissor the previous wave already uses. The texel MUST be the whole part of the texture coordinate at that pixel.
- **FR-003**: A triangle with no texture, with shade, or with depth, and a rectangle in one-cycle or two-cycle mode, MUST write no pixel and MUST NOT stop the run. With no color image set, or with the scissor still empty, a triangle MUST write no pixel and the run MUST continue.
- **FR-004**: A triangle this wave refuses MUST write none of its pixels and MUST stop the run. Refusal includes a nonzero edge fraction, a negative texel, a texel or pixel past memory, perspective, a palette lookup, alpha compare, a tile the previous wave will not copy, a color image other than 16-bit RGBA, and more than 64 covered pixels.
- **FR-005**: The previous wave's fill and copy pictures MUST still match, including the byte past the fill image. The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum MUST still match. Physical `0x04900000` MUST still be an error. The same bytes MUST present the same pixels on a second run. Reading a list MUST NOT advance the timer.

### Key Entities

- **Triangle**: One command whose edges and texture steps select covered pixels. This wave paints it only in the case the edge cases name.
- **Texel**: One 16-bit color already loaded into texture memory. The presented channels are the expansion the video wave already defines.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The 2 by 2 triangle presents red, green, blue, and white at the four covered pixels. The next pixel on each row is unchanged. A byte past the image is unchanged. A second run matches.
- **SC-002**: The previous 8 by 8 fill is still 64 red pixels. The previous copy still presents its four texels and its flipped block.
- **SC-003**: A fractional edge and a 65-pixel triangle write no pixel and stop the run. A depth triangle writes no pixel and does not stop the run.
- **SC-004**: The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum still match.

## Assumptions

- The pinned triangle is the whole picture this wave adds. Perspective correction and depth are later work, and later waves do not require this triangle.
- If that pinned triangle cannot be made to match, this wave ends stopped: the previous wave's pixels stay as they are, and textured triangles stay unpainted.
- The edge walk is a documented subset that stays on whole pixels. It is not the full edge stepper.
