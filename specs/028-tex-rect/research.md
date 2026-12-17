# Research: Texture rectangle

## Decision: Call the copy sampler from one-cycle mode

**Rationale**: Copy mode already paints this rectangle at one texel
per pixel, with the same coordinates and the same block load. The
one-cycle path was a no-op for these opcodes. Sending them through
that sampler paints the pin without a second sampler. The texel
replaces the pixel. The blend bit stays clear in the fixture.

**Alternatives considered**: A combiner input would be a later wave.
Leaving one-cycle as a no-op would keep a display list from painting.
