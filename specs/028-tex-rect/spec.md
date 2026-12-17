# Feature Specification: Texture rectangle

**Feature Branch**: `028-tex-rect`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 028. A one-cycle texture rectangle paints nearest 16-bit texels. The texel replaces the pixel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Paint the four texels (Priority: P1)

One-cycle mode, opcodes for a texture rectangle and its flipped form,
samples nearest 16-bit texels. The step is one texel per pixel. The
texel replaces the pixel. The four texels of the copy pin appear. A
pixel outside the rectangle is unchanged. A second run matches.

**Why this priority**: A 2D picture is this rectangle. Copy mode
already paints it. One-cycle mode is the mode a display list uses.

**Independent Test**: Run the one-cycle list and read the eight pixels of the row.

**Acceptance Scenarios**:

1. **Given** the four texels red, green, blue, and white, **When** the one-cycle rectangle paints, **Then** those four pixels appear and the fifth pixel stays clear.
2. **Given** the same list, **When** it runs again, **Then** the eight pixels match.

---

### User Story 2 - Refuse a different step (Priority: P1)

A step other than one texel per pixel writes none of its own pixels
and stops the run. Fill, copy, and the primitive rectangle keep the
pixels already pinned.

**Why this priority**: A silent no-op would hide a step this wave does not sample.

**Independent Test**: Change the horizontal step and read the first pixel.

**Acceptance Scenarios**:

1. **Given** a horizontal step other than one texel per pixel, **When** the rectangle runs, **Then** the first pixel is unchanged and the run stops.
2. **Given** the copy rectangle, **When** its test runs, **Then** its four texels still match.

---

### Edge Cases

- The texture is loaded with the block load the rectangle wave already accepts.
- There is no perspective. A triangle is unchanged.
- The flipped rectangle swaps the axes, as copy mode already does.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A one-cycle texture rectangle MUST replace each covered pixel with the nearest 16-bit texel at one texel per pixel.
- **FR-002**: A pixel outside the rectangle MUST stay unchanged.
- **FR-003**: Any other step MUST write nothing and stop the run.
- **FR-004**: A second run MUST match. The copy rectangle MUST still match.

### Key Entities

- **Texture rectangle**: The two-word command in one-cycle mode.
- **Texel**: A 16-bit color from the block load, expanded the way a 16-bit pixel is presented.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The row is red, green, blue, white, then clear.
- **SC-002**: A different step leaves the first pixel unchanged.
- **SC-003**: The copy rectangle still shows those four texels.

## Assumptions

- One texel per pixel is the copy step already pinned: the horizontal step is `0x1000` and the vertical step is `0x0400`.
- The blend bit is clear. The texel replaces the pixel.
