# Research: Clamp

## Decision: The edge is the tile size, with the fraction dropped

**Rationale**: Set Tile Size is the command that names the inclusive
texel range. The coordinates are 10.2. Dropping the low two bits
matches the way a rectangle edge drops its fraction. A sample past
that integer edge repeats the edge texel. Mask 0 is required, so the
range is this size and not a wrapped power of two.

**Alternatives considered**: Clamping to whatever texels happen to sit
in texture memory would repeat a texel past the tile. Refusing every
clamp bit would keep a display-list tile from painting.
