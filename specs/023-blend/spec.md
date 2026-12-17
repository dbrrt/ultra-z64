# Feature Specification: Blend

**Feature Branch**: `023-blend`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 023. One-cycle mode blends the primitive color with the pixel already in the color image. One equation, no texture, no coverage wrap, and no dither. A pixel outside the rectangle is unchanged."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Blend red with green at half (Priority: P1)

The color image already holds green. A one-cycle rectangle of primitive
red, with the blend enabled, replaces each covered pixel with half of
red plus half of the green already stored. The presented channels are
`(123, 123, 0)`. A second run of the same lists matches.

**Why this priority**: This is the one blend a later picture can rely
on. Until the triple matches, the equation is not pinned.

**Independent Test**: Fill the 8 by 8 rectangle with green, then blend
primitive red over it.

**Acceptance Scenarios**:

1. **Given** an 8 by 8 image of green `(0, 255, 0, 0)`, **When** primitive red is blended over it, **Then** every pixel is `(123, 123, 0, 0)`.
2. **Given** a fresh machine and the same two lists, **When** they run again, **Then** the 64 pixels match the first run.
3. **Given** the blend, **When** it runs, **Then** no texel is read and no coverage or dither is applied.

---

### User Story 2 - Leave the rest of the picture alone (Priority: P1)

A blend that covers only the first pixel leaves the next pixel green.
With the blend disabled, the primitive rectangle from wave 020 is still
64 red pixels.

**Why this priority**: A blend that painted the whole image would hide
a missed edge. The unblended rectangle is the picture already pinned.

**Independent Test**: Blend one pixel of red over green, and present
the wave 020 rectangle with the blend off.

**Acceptance Scenarios**:

1. **Given** the green image, **When** the blend covers only the first pixel, **Then** that pixel is `(123, 123, 0, 0)` and the next pixel stays `(0, 255, 0, 0)`.
2. **Given** the wave 020 list, **When** it is presented, **Then** the 64 pixels are `(255, 0, 0, 0)`.

---

### Edge Cases

- The blend is mode bit 6. When it is clear, the rectangle writes the primitive color as wave 020 does.
- The equation is one half sum per channel. Each memory channel is expanded by repeating the top bits of its 5-bit field. The sum of that channel and the primitive channel is shifted right by one, discarding the low bit. The result is packed back to 5 bits with the alpha bit clear.
- Red is primitive `(255, 0, 0)`. Green in memory is `(0, 255, 0)`. Half of each is 127, and 127 packs to the 5-bit field 15, which presents as 123.
- Alpha is not an input. The stored alpha bit stays clear, so the presented alpha is 0.
- No texture is sampled. Coverage is not wrapped. The discarded low bit is not added back as dither.
- A pixel the rectangle does not cover is unchanged. The fill rectangle still matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: With the blend enabled, a one-cycle rectangle MUST replace each covered pixel with the half sum of the primitive color and the color already stored. Red over green MUST present `(123, 123, 0, 0)`.
- **FR-002**: A second run of the same lists MUST present the same 64 pixels.
- **FR-003**: A one-pixel blend MUST leave the next pixel unchanged. With the blend disabled, the wave 020 rectangle MUST still be 64 red pixels. No texel, coverage wrap, or dither MUST be used.

### Key Entities

- **Blend**: Mode bit 6 and the half-sum equation.
- **Stored pixel**: The 16-bit color already in the image, expanded before the sum.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Red blended with green presents `(123, 123, 0, 0)` on all 64 pixels. A second run matches.
- **SC-002**: The pixel beside a one-pixel blend stays green `(0, 255, 0, 0)`.
- **SC-003**: The unblended primitive rectangle is still 64 red pixels.

## Assumptions

- The color image is 16-bit, as in the primitive-color wave.
- The half sum is integer arithmetic. The low bit of the sum is discarded.
