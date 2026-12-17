# Research: Textured triangles

## Decision: Paint while the list is read

**Rationale**: Wave 014 traces a command, then paints it, before the
end write returns. A triangle uses that same order. A refusal writes
none of that command's pixels. Earlier commands in the same list stay
painted and stay in the trace.

**Alternatives considered**: Painting from the trace afterward would
need a second pass. Rolling the whole transfer back would hide a fill
that an earlier command already pinned.

## Decision: Whole-pixel span walk

**Rationale**: The commands page stores edge Y as a signed 14-bit 11.2
value and edge X as a signed 15.16 value. This wave accepts a triangle
only when those fractions are zero, so every edge sits on a pixel
boundary. Rows run from the top Y, included, to the bottom Y, excluded.
Above the middle Y the second edge is the middle X. At and below it
the second edge is the lower X. The flag in the command selects which
edge is on the left. Covered x runs from the left edge, included, to
the right edge, excluded, and the wave 014 scissor then keeps the
pixel. The walk is in-tree. It is not the page's subpixel edge stepper
and it does not use the perspective W.

**Alternatives considered**: Stepping the real slopes through subpixel
coverage would pin pixels this wave has no second fixture for. Sending
those triangles back unpainted, without an error, would hide a
fraction that the fixture might later depend on. Refusing them keeps
the pin on whole pixels.

## Decision: Nearest texel, then one write

**Rationale**: Texture coefficients are signed 16.16 in the low half
of six words: S, dS/dx, dS/dy, T, dT/dx, dT/dy. The texel index is the
arithmetic whole part. S and T at the left of a row start at the
command values plus dS/dy and dT/dy once per row below the top. Each
pixel to the right adds dS/dx and dT/dx. The two words after those six
are kept in the trace and ignored. The covered pixels are checked
first, into a 64-entry span list, and written only after every one of
them has a texel and a destination. A negative index, a miss in
texture memory, a destination outside main memory, or a 65th span
refuses the triangle before any of its pixels are stored.

**Alternatives considered**: Writing each pixel as it is found would
leave a partial triangle when a later pixel is refused. Perspective
divide would require the W words this wave does not pin.

## Decision: Same tile and same mode refusals as copy

**Rationale**: The triangle reads the tile wave 014 already loads. A
tile that is not plain RGBA16 is refused. Perspective, a palette
lookup, and alpha compare are the same mode bits copy mode refuses. A
missing color image, or an empty scissor, writes nothing and does not
stop the run, matching a rectangle. Shade, depth, a missing texture
bit, and any cycle other than one-cycle write nothing and do not stop
the run.

**Alternatives considered**: Painting a shaded triangle from the shade
words would add Gouraud color this wave did not pin. Treating every
other triangle opcode as a hard error would stop the wave 014 fixture,
which still sends a non-textured triangle.
