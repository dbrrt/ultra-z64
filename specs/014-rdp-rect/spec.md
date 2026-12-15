# Feature Specification: RDP Rectangles

**Feature Branch**: `014-rdp-rect`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 014. Fill and copy rectangles in the presented frame."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Present a filled rectangle (Priority: P1)

A caller writes a command list that sets a color image, a scissor, fill
mode, a fill color, and a rectangle. After the list is read, the
presented frame shows that color inside the rectangle. A pixel outside
the rectangle is unchanged. A second run of the same bytes presents the
same frame.

**Why this priority**: This is the first picture the display processor
paints. The previous wave only recorded the rectangle.

**Independent Test**: Fill an 8 by 8 rectangle with one 16-bit color,
present it, and compare all 64 pixels. Repeat the run.

**Acceptance Scenarios**:

1. **Given** an 8 by 8, 16-bit color image and a fill rectangle covering pixels 0 through 7 in both axes, with both halves of the fill color equal to `0xF800`, **When** the list is read and the frame is presented, **Then** every pixel is red 255, green 0, blue 0, alpha 0, and a byte just past the image is unchanged.
2. **Given** the same rectangle and a fill color whose high half is `0xF800` and whose low half is `0x07C0`, **When** the frame is presented, **Then** each even x is red 255, green 0, blue 0, alpha 0, and each odd x is red 0, green 255, blue 0, alpha 0.
3. **Given** a 32-bit color image and a fill color of red 255, green 0, blue 0, alpha 255, **When** the frame is presented, **Then** each covered pixel is those four channels.
4. **Given** a second run with the same bytes, **When** it finishes, **Then** the presented pixels match the first run.

---

### User Story 2 - Present a copied rectangle (Priority: P1)

A caller loads 16-bit texels into texture memory and draws a texture
rectangle in copy mode. The presented pixels are those texels, one per
pixel. A flipped rectangle exchanges the two axes. A pixel outside the
rectangle is unchanged.

**Why this priority**: Copy is the other rectangle this wave promised.
Fill alone does not move an image.

**Independent Test**: Copy four known texels into one row, then copy a
2 by 2 image with the axes exchanged.

**Acceptance Scenarios**:

1. **Given** four 16-bit texels `0xF800`, `0x07C0`, `0x003E`, and `0xFFFF` loaded in that order, and a copy rectangle covering pixels `(0, 0)` through `(3, 0)`, **When** the frame is presented, **Then** those pixels are red, green, blue, and white as the video wave expands those texels, and pixel `(4, 0)` is unchanged.
2. **Given** a 2 by 2 image whose first row is `0xF800`, `0x07C0` and whose second row is `0x003E`, `0xFFFF`, **When** an unflipped copy covers pixels `(0, 0)` through `(1, 1)`, **Then** the presented block matches that image.
3. **Given** the same 2 by 2 image, **When** a flipped copy covers the same pixels, **Then** `(0, 0)` is red, `(1, 0)` is blue, `(0, 1)` is green, and `(1, 1)` is white.

---

### User Story 3 - Leave everything else unpainted (Priority: P2)

A triangle still changes no pixel. A rectangle in one-cycle or
two-cycle mode changes no pixel. The command trace from the previous
wave still matches, including the byte that wave left untouched. A
rectangle that would write outside main memory, or that uses a color
image this wave does not paint, writes nothing and stops the run.

**Why this priority**: The pinned pictures are only fill and a one-texel
copy. A guessed blend or a partial write would pin the wrong pixels.

**Independent Test**: Read the previous wave's three-command list, then
read one list whose color image lies outside main memory.

**Acceptance Scenarios**:

1. **Given** the previous wave's fixture list, **When** it is read, **Then** the trace is unchanged from that wave and the sentinel byte is unchanged.
2. **Given** a fill list that also contains a triangle, **When** it is read, **Then** the fill rectangle is painted and the triangle writes no pixel.
3. **Given** a color image outside main memory, **When** a fill rectangle is read, **Then** no pixel changes and the run stops.
4. **Given** the wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum, **When** this wave's tests run, **Then** those results still match. Physical `0x04900000` is still an error.

---

### Edge Cases

- A coordinate's fractional part is dropped on the upper left. A fractional part other than zero on the lower right moves that edge to the next whole pixel. Both edges are then included. Upper left 0.75 and lower right 7.0 cover pixels 0 through 7. Lower right 7.25 covers through pixel 8.
- The scissor uses that same rounding. A pixel is kept when its x runs from the upper-left x through the lower-right x, and its y runs from the upper-left y up to but not including the lower-right y. A pixel outside the scissor is unchanged. The interlace bits do not change which rows are painted.
- Each row of the color image is the width the color-image command names. A rectangle on the second row does not change the first row.
- A texture rectangle in fill mode paints the fill color and ignores its texel words.
- A fill rectangle in copy mode writes no pixel and stops the run.
- No color image has been set, or the scissor is still empty: a rectangle writes no pixel and the run continues.
- A color-image size other than 16-bit or 32-bit, a format other than the one the presented frame already uses, a copy onto a 32-bit image, a texel step other than one texel per pixel, or a tile that clamps, mirrors, shifts, uses a palette, compares alpha, or corrects perspective: that rectangle writes no pixel and the run stops.
- A rectangle that would write past the end of main memory writes none of its pixels and stops the run.
- A load that would write past the end of texture memory writes none of that load and stops the run.
- The previous wave's trace, current address, display interrupt, and pipe flag still follow that wave. This wave adds pixels and does not change those rules.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: In fill mode, a fill rectangle and a texture rectangle MUST write the fill color into every covered pixel of the color image and MUST leave every other byte of main memory unchanged. The write MUST finish before the end-address write returns.
- **FR-002**: Coverage MUST follow the rounding and the inclusive edges in the edge cases. The scissor MUST then keep the pixels named there. The interlace bits MUST NOT drop rows.
- **FR-003**: On a 16-bit color image, an even x MUST use the high half of the fill color and an odd x MUST use the low half. On a 32-bit color image, the fill color MUST be the red, green, blue, and alpha channels of each covered pixel, in the order the presented frame already uses.
- **FR-004**: In copy mode, a texture rectangle MUST place one 16-bit texel in each covered pixel of a 16-bit color image. A load earlier in the same list MUST be visible to that rectangle. A flipped rectangle MUST exchange the axes. The presented channels MUST be the expansion the video wave already defines.
- **FR-005**: A triangle, and a rectangle in one-cycle or two-cycle mode, MUST write no pixel and MUST NOT stop the run. A rectangle this wave refuses, a color image outside main memory, a rectangle past the end of main memory, and a load past the end of texture memory MUST write nothing for that operation and MUST stop the run.
- **FR-006**: With no color image set, or with the scissor still empty, a rectangle MUST write no pixel and the run MUST continue. The previous wave's fixture MUST still match, including its sentinel byte. The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum MUST still match. Physical `0x04900000` MUST still be an error.
- **FR-007**: The same bytes MUST present the same pixels on a second run. Reading a list MUST NOT advance the timer.

### Key Entities

- **Color image**: The main-memory rectangle that receives pixels, with a size of 16 or 32 bits and a row width.
- **Fill color**: The 32-bit value fill mode writes. On a 16-bit image it is two consecutive pixels.
- **Scissor**: The inclusive-x, exclusive-y window. Pixels outside it are not written.
- **Texture memory**: The memory a load fills and a copy rectangle reads. A copy uses one texel per painted pixel.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The 8 by 8 fill of `0xF800` presents 64 red pixels, a byte past the image is unchanged, and a second run matches.
- **SC-002**: A 16-bit fill with two different halves presents even and odd columns from those halves. A 32-bit fill presents its four channels.
- **SC-003**: The four-texel copy presents those texels in order. The flipped 2 by 2 presents the exchanged axes. A pixel outside the copy is unchanged.
- **SC-004**: The previous wave's trace and sentinel still match. A triangle adds no pixel. A color image outside main memory adds no pixel and stops the run. The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum still match.

## Assumptions

- The list is still read when the end address is written, as the previous wave defined. Paint happens in that same step. A setting applies to every later command in the list. Sync commands do not insert a wait, because nothing in this player is still drawing when the write returns.
- Cold boot leaves the cycle type in one-cycle mode, the color image unset, the scissor empty, the fill color zero, and texture memory zero. The previous wave's fixture never leaves that state, so it still paints nothing.
- The 4-pixel write grouping and the memory-corruption notes on the commands page are not reproduced. Each covered pixel is written on its own. A fixture in this wave uses a left edge on a multiple of 4 pixels and a right edge one pixel before the next multiple, which is the safe case that page asks for.
- Copy mode's one-texel-per-pixel step is the 16-bit step on that page: four texels per 64-bit group, which is one texel per pixel. A flipped rectangle keeps that step and exchanges the axes. Any other step is refused rather than sampled.
- Clamp, mirror, shift, palette, alpha compare, and perspective are refused. Depth is not written. One-cycle and two-cycle rectangles need the combiner and the blender, which belong to a later wave.
- The color format of a painted image is the format the presented frame already expands. Width on the wire is the field the contract will name. Texture memory is 4 KiB.
