# Feature Specification: Clamp

**Feature Branch**: `029-clamp`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 029. Clamp with mask 0 repeats the edge texel."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Repeat the edge (Priority: P1)

The tile may clamp s, t, or both, with mask 0. A sample past the edge
repeats the edge texel. One pixel past the last texel of a two-texel
row repeats the second texel.

**Why this priority**: A tile in a display list sets clamp. Without it
the sample is refused and the rectangle writes nothing.

**Independent Test**: Paint three pixels from two texels and read the third.

**Acceptance Scenarios**:

1. **Given** red then green, and clamp on s, **When** the rectangle is one pixel past the green texel, **Then** the pixels are red, green, green.
2. **Given** the next pixel, **When** the rectangle ends, **Then** that pixel stays clear.

---

### User Story 2 - Refuse mirror (Priority: P1)

Mirror, a nonzero shift, a nonzero mask, and perspective write nothing
and stop the run. The unclamped rectangle from wave 028 still matches.

**Why this priority**: Those modes are not this wave. They must not paint a wrong texel.

**Independent Test**: Set mirror and read the first pixel.

**Acceptance Scenarios**:

1. **Given** a tile with mirror set, **When** the rectangle runs, **Then** the first pixel is unchanged and the run stops.
2. **Given** the wave 028 rectangle on a tile with clamp clear, **When** it runs, **Then** the row is red, green, blue, white, then clear.

---

### Edge Cases

- The edge is the tile size, in texels, after the fraction is dropped.
- Clamp may be set after the block load. The load itself still requires a tile without clamp.
- A triangle stays as wave 015 left it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Clamp with mask 0 MUST repeat the edge texel.
- **FR-002**: One pixel past the last texel MUST show that texel. A pixel outside the rectangle MUST stay unchanged.
- **FR-003**: Mirror, a nonzero shift, a nonzero mask, or perspective MUST write nothing and stop the run.
- **FR-004**: The wave 028 rectangle, with clamp clear, MUST still match.

### Key Entities

- **Edge**: The inclusive texel range from the tile size.
- **Clamp**: The sample is moved into that range. It is not rejected.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The three pixels are red, green, green.
- **SC-002**: A mirrored tile leaves the first pixel unchanged.
- **SC-003**: The unclamped row is still red, green, blue, white, then clear.

## Assumptions

- Mask 0 means the range is the tile size, not a power-of-two mask.
- The tile size is set before the rectangle samples.
