# Research: Primitive color

## Decision: Pack the top 5 bits and clear the alpha bit

**Rationale**: The fill pin's red is `0xF800`, which presents as
`(255, 0, 0, 0)`. The top 5 bits of a channel of 255 are 31, and an
alpha bit of 0 presents as 0. Primitive red `255, 0, 0` therefore
matches the fill pin. Green `0, 255, 0` presents as `(0, 255, 0, 0)`.

**Alternatives considered**: Keeping the primitive alpha bit would
present red as `(255, 0, 0, 255)` and miss the fill pin. Reading a
texel would make this the textured-triangle wave.

## Decision: Paint only command 0x36 in one-cycle mode

**Rationale**: The rectangle is the same command as the fill pin. A
texture rectangle stays unpainted. A triangle stays unpainted. Two-cycle
mode stays unpainted. With no primitive color stored, the rectangle
writes nothing and does not stop the run.

**Alternatives considered**: Painting every one-cycle opcode would
cover triangles this wave excludes.
