# Research: RSP Vector

## Decision: One vector operation in the scalar step

- **Decision**: The vector encoding retires in the same step as the
  instruction word. There is no second pipeline.
- **Rationale**: Wave 011 already retires one instruction per step.
  A separate vector clock would change that budget.
- **Alternatives considered**: Pairing a scalar opcode with a vector
  opcode in one word. The instruction word is one or the other.

## Decision: Element selector

- **Decision**: Selector 0 and 1 use each lane. Selector 2 and 3 repeat
  pairs. Selectors 4 through 7 repeat groups of four. Selectors 8
  through 15 broadcast one lane.
- **Rationale**: That is the selector the vector instructions share.
- **Alternatives considered**: Treating every nonzero selector as a
  broadcast. Pair and group selectors would be wrong.

## Decision: Fractional multiply rounds before the saturating slice

- **Decision**: The accumulator receives the signed product, shifted
  left one, plus `0x8000`. The destination lane is the saturated middle
  slice. The product of the two most negative lanes saturates to the
  largest positive lane value.
- **Rationale**: The binary point of a fractional lane sits at bit 15.
  The extra `0x8000` is the round. The doubled most-negative product
  does not fit in a signed lane.
- **Alternatives considered**: Truncating the product. That misses the
  round and the saturation case.

## Decision: Reciprocal tables are computed here

- **Decision**: The reciprocal and reciprocal-square-root steps read
  fixed tables built in `vu.zig`.
- **Rationale**: The standard library has no RSP reciprocal step. The
  plan names the tables.
- **Alternatives considered**: Leaving those encodings as stops. The
  contract lists them.
