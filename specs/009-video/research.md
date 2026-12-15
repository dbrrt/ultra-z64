# Research: Video

## Decision: Identity scale only

- **Decision**: Horizontal and vertical scale must equal `0x400` in the
  low 12 bits. Any other value returns an error and no pixels. Subpixel
  offsets must be zero.
- **Rationale**: `0x400` is the 2.10 value programs write for one source
  pixel per output pixel. Resampling is a different algorithm and a
  different pin.
- **Alternatives considered**: Nearest-neighbor for every scale. That
  would pin a guess.

## Decision: Height from the vertical range

- **Decision**: Start is bits 25:16 of the vertical video register. End
  is bits 9:0. Height is `(end - start) / 2`, rounded down. The fixture
  sets start and end 16 apart so the height is 8.
- **Rationale**: Those are the field positions the video interface uses.
  Dividing by two matches a progressive frame made of half-lines. The
  fixture does not depend on a 240-line NTSC constant.
- **Alternatives considered**: Hard-coding 240. A program that asks for
  8 lines would get a tall empty frame.

## Decision: RCP interrupt is IP2

- **Decision**: Any unmasked MI interrupt sets Cause bit 10. The video
  bit is MI interrupt bit 3. The CPU takes the interrupt when Status
  bit 10 and Status bit 0 are set and both exception levels are clear.
- **Rationale**: The RCP is wired to IP2, which is bit 10. The timer
  remains IP7 from wave 004.
- **Alternatives considered**: Using a new exception code. The manual
  uses the interrupt code for both.

## Decision: 16-bit expansion repeats the top bits

- **Decision**: A 5-bit channel `abcde` becomes `abcdeabc`. The alpha
  bit is `00000000` or `11111111`.
- **Rationale**: Repeating the top bits is the usual exact expansion of
  a 5-bit field into 8 bits. Shifting and filling zeros darkens every
  frame.
- **Alternatives considered**: Shift left by 3 and fill zeros. Simpler,
  and dimmer than the source.
