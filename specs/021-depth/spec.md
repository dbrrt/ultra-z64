# Feature Specification: Depth

**Feature Branch**: `021-depth`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 021. A 16-bit depth compare of two rectangles. The nearer color remains. An equal depth does not replace it. The wave 020 rectangle, with no depth image, still matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Keep the nearer color (Priority: P1)

Two rectangles share the same pixels. The depth image starts at
`0xFFFF`. Red at depth 1 replaces that far value. Green at depth 2
does not replace red. Green at depth 0 does replace red.

**Why this priority**: This is the compare. Until the farther color
loses, a later rectangle always wins.

**Independent Test**: Draw red at depth 1, then green at depth 2, and
the same pair with green at depth 0.

**Acceptance Scenarios**:

1. **Given** a depth image of `0xFFFF`, **When** red is drawn at depth 1, **Then** the pixel is `(255, 0, 0, 0)` and the depth is 1.
2. **Given** that pixel, **When** green is drawn at depth 2, **Then** the pixel stays red and the depth stays 1.
3. **Given** red at depth 1, **When** green is drawn at depth 0, **Then** the pixel is `(0, 255, 0, 0)` and the depth is 0.

---

### User Story 2 - Leave an equal depth alone (Priority: P1)

Green at the same depth as the red already stored does not replace
the color or the depth. With the depth compare off, the wave 020
rectangle still paints red and does not read the depth image.

**Why this priority**: An equal depth that replaced the color would
flicker. The earlier rectangle must survive when no depth image is used.

**Independent Test**: Draw green at depth 1 over red at depth 1, and
present the wave 020 rectangle.

**Acceptance Scenarios**:

1. **Given** red at depth 1, **When** green is drawn at depth 1, **Then** the pixel stays red and the depth stays 1.
2. **Given** the wave 020 list and no depth compare, **When** it is presented, **Then** the 64 pixels are red `(255, 0, 0, 0)`.

---

### Edge Cases

- The depth image is 16-bit, command `0x3E`, at `0x2000` for this pin, with the same width as the color image.
- The rectangle's depth is command `0x2E`, bits 31:16. Depth 1 is `0x2E00000000010000`. Depth 2 is `0x2E00000000020000`. Depth 0 is `0x2E00000000000000`.
- Compare is mode bit 4. Update is mode bit 5. Both are set for this pin. A smaller unsigned depth is nearer and replaces the color and the depth. An equal or greater depth replaces neither.
- With compare clear, the rectangle paints as wave 020 and does not read the depth image.
- With compare set and no 16-bit depth image, the rectangle writes no color.
- The fill rectangle still matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A smaller unsigned depth MUST replace the color and the depth. Red at depth 1 then green at depth 2 MUST leave red. Green at depth 0 MUST leave green.
- **FR-002**: An equal depth MUST leave the color and the depth unchanged.
- **FR-003**: With the compare clear, the wave 020 rectangle MUST still be 64 red pixels. The fill rectangle MUST still match.

### Key Entities

- **Depth image**: One 16-bit unsigned value per pixel. The pin starts it at `0xFFFF`.
- **Primitive depth**: The unsigned depth of the rectangle being drawn.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Red at depth 1 survives green at depth 2. Green at depth 0 replaces red.
- **SC-002**: Green at depth 1 leaves red in place. The wave 020 rectangle is still 64 red pixels.

## Assumptions

- The far value in the pin is `0xFFFF`, written into the depth image before the first rectangle. A depth of 0 is nearer than 1.
- This wave compares rectangles. It does not compare a triangle.
