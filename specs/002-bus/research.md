# Research: Physical bus

## Decision: Only kseg0 and kseg1 until the TLB wave

- **Decision**: Virtual addresses `0x80000000`–`0x9FFFFFFF` and
  `0xA0000000`–`0xBFFFFFFF` map to the low 29 bits. User addresses and
  kseg2/kseg3 are errors in this wave.
- **Rationale**: Those two segments are the direct kernel windows the
  VR4300 defines. The TLB wave is what makes the other segments legal.
  Returning zero for them would violate principle III.
- **Alternatives considered**: A flat identity map of the low 32 bits.
  That would let a user address touch RDRAM before the TLB exists.

## Decision: The permanent unknown pin is `0x04900000`

- **Decision**: Tests that must keep failing after later waves use
  physical `0x04900000`. RCP device bases are not used as permanent pins.
- **Rationale**: n64brew marks `0x04900000`–`0x04FFFFFF` unmapped. Round
  2 maps DMEM, PI, VI, SI, and AI. It does not map `0x04900000`.
- **Alternatives considered**: Pinning the VI base as an error. Wave 009
  would break that pin.

## Decision: Cartridge stores fail

- **Decision**: The window at `0x10000000` is read-only. A store is an
  error and the image is unchanged.
- **Rationale**: The cartridge ROM is not writable. Save RAM lives at
  another physical base and is a later wave.
- **Alternatives considered**: Ignoring the store. That hides a program
  that thinks it patched the ROM.

## Decision: No RDRAM mirrors

- **Decision**: Only the chosen 4 or 8 MiB responds. The rest of
  `0x00000000`–`0x03EFFFFF`, and the RDRAM register block at
  `0x03F00000`, are errors.
- **Rationale**: Mirrors and chip registers are a different device. Boot
  writes the memory size software reads and does not need those
  registers in round 1.
- **Alternatives considered**: Wrapping every access modulo the size.
  Real software that probes the size would see a false expansion.
