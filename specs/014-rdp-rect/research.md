# Research: RDP rectangles

## Decision: Paint while the list is read

**Rationale**: The previous wave finishes a transfer inside the end write.
The rectangle is in memory before that write returns, which is when the
presented frame can show it. Each command is traced, then painted. A
refusal writes none of that command's pixels. Earlier commands in the
same list stay painted and stay in the trace.

**Alternatives considered**: Painting from the trace afterward would
need a second pass and a rule for a list that stops in the middle.
Rolling the whole transfer back would hide a fill that the spec says
remains when a later triangle is only recorded.

## Decision: Whole pixels, then the scissor

**Rationale**: The commands page gives fill and copy coordinates in
10.2. The upper left drops its fraction. A nonzero fraction on the
lower right moves that edge to the next pixel. Both edges are included.
The scissor uses the same rounding, keeps x through its lower right,
and keeps y up to but not including its lower right. Interlace bits
are ignored, as the video wave already ignores interlace.

**Alternatives considered**: Exclusive lower-right edges are the
one-cycle rule. This wave does not paint one-cycle rectangles.

## Decision: The fill color is written per pixel

**Rationale**: The commands page repeats the 32-bit fill color. On a
16-bit image the high half is the even x and the low half is the odd x.
On a 32-bit image the word is red, green, blue, alpha, which is the
order the presented frame already reads. The 4-pixel grouping and the
memory-corruption notes are not reproduced.

**Alternatives considered**: Writing 64 bits at a time would make a
one-pixel rectangle depend on its neighbors. The spec pins each pixel.

## Decision: Copy is one texel per pixel, or it is refused

**Rationale**: For a 16-bit image the commands page steps four texels
per 64-bit group, which is one texel per pixel. The derivative words
that mean that step are `dsdx = 0x1000` and `dtdy = 0x0400`. The start
texel is a non-negative s10.5 value with a zero fraction. A flipped
rectangle exchanges the axes and keeps those derivatives. Any other
step, a sign, or a fraction is refused. Clamp, mirror, shift, a
nonzero mask, a palette, a lookup, alpha compare, and perspective are
refused. A 32-bit destination is refused because that page says copy
mode is unavailable there.

**Alternatives considered**: Sampling an arbitrary derivative would
claim the 4-wide write path this wave does not pin. Painting one-cycle
texture rectangles would require the combiner, which is a later wave.

## Decision: Load Block and Load Tile fill texture memory

**Rationale**: A copy reads texture memory. Load Block copies
`(lower_right.s - upper_left.s) + 1` texels, which is the inclusive
count libultra programs, and only when `dxt` is zero. Load Tile copies
the inclusive rectangle after the 10.2 fraction is required to be zero.
A load that would leave the 4 KiB texture memory, or that would read
past main memory, writes none of that load. The commands page says a
load past the end wraps. This wave refuses it instead, matching the
spec.

**Alternatives considered**: Wrapping texture memory would pin a case
the spec tells the wave to stop. A nonzero `dxt` swaps words on odd
rows, which the pinned copies do not need.

## Decision: An unset image and an empty scissor paint nothing

**Rationale**: Cold boot leaves the cycle type in one-cycle mode, the
color image unset, and the scissor at zero. A zero scissor has no
included row. The previous wave's fixture never leaves that state, so
its sentinel stays unchanged. One-cycle and two-cycle rectangles, and
triangles, write no pixel and do not stop the run.

**Alternatives considered**: Treating address zero as a configured
image would paint the previous fixture into the command list.
