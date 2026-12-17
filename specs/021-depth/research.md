# Research: Depth

## Decision: Smaller unsigned depth wins

**Rationale**: The pin starts the image at `0xFFFF` and draws depth 1,
then depth 2. Depth 2 must lose, so a smaller value is nearer. An
equal value loses as well, which is what "an equal depth does not
replace the color" asks for. The passing pixel writes both the color
and the depth when the update bit is set.

**Alternatives considered**: A greater-than compare would let depth 2
replace depth 1, which misses the pin. Treating 0 as empty would make
the first draw special and would hide the far value.

## Decision: Compare only when mode bit 4 is set

**Rationale**: The wave 020 rectangle uses a mode word whose low bits
are clear. That path must not read the depth image. Bit 4 is the
compare and bit 5 is the update. Both are set together in the pin.
With the compare set and no 16-bit depth image, the rectangle writes
no color.

**Alternatives considered**: Always comparing would change the wave
020 rectangle whenever a depth image happened to be set.
