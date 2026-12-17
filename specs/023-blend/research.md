# Research: Blend

## Decision: Half sum, then pack the top 5 bits

**Rationale**: The roadmap asks for one named equation and a pinned
triple. Half of primitive red `(255, 0, 0)` and memory green
`(0, 255, 0)` is `(127, 127, 0)`. The top 5 bits of 127 are 15, and
repeating those bits presents 123. The alpha bit stays clear, so the
presented pixel is `(123, 123, 0, 0)`. The memory channel is expanded
the same way a 16-bit pixel is presented, so a stored green of
`0x07C0` contributes 255, not the raw field 31.

**Alternatives considered**: Averaging the 5-bit fields first would
present a different triple and would skip the expansion the picture
already uses. A full blender mux would be more than the one equation
this wave names.

## Decision: Mode bit 6 enables it

**Rationale**: Bits 4 and 5 are the depth compare and update. Bit 0 is
the alpha compare. Bit 6 is free. When it is clear, the rectangle
writes the primitive color and the wave 020 pin is unchanged. No
texture is read, coverage is not wrapped, and the discarded low bit
is not dithered back in.

**Alternatives considered**: Always blending would change the unblended
red rectangle. A texture input would make this the textured-triangle
wave.
