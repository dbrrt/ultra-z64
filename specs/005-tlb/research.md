# Research: TLB

## Decision: Scan all 32 entries

- **Decision**: Probe and translation walk the 32 entries in index
  order. The first match wins. Two matches stop the run, because the
  manual calls that undefined.
- **Rationale**: Thirty-two entries make a scan obvious and testable.
  A hashed table would need its own pins.
- **Alternatives considered**: A hash map. Harder to pin, and it hides
  a double match.

## Decision: xkphys is a direct window

- **Decision**: When the kernel 64-bit bit is set, an address whose top
  bits select xkphys uses physical bits 31:0. Bits 58:32 must be zero
  or the access is an address error. The cache-attribute bits are
  ignored.
- **Rationale**: Kernel copies on this CPU use that window. Leaving it
  unmapped would stop those programs at an address the manual defines.
- **Alternatives considered**: Sending xkphys through the TLB. That is
  not the VR4300 map.

## Decision: Random decrements

- **Decision**: Random starts at 31 when Wired is 0. Each retired
  instruction decrements it, and it wraps to 31 when it would pass
  below Wired.
- **Rationale**: The VR4300 decrements Random. Incrementing it would
  disagree with a program that watches the register.
- **Alternatives considered**: A constant Random. TLBWR tests would not
  match the manual.
