# Research: RSP partial word

## Decision: Reuse the integer core's big-endian merge

**Rationale**: LWL, LWR, SWL, and SWR are the same four merges the
integer core already pins. The RSP register is 32 bits, so the merge
stops at the word. The address is masked to 12 bits first, which is
the data-memory rule from the scalar wave, and the aligned word then
lies inside those 4 KiB.

**Alternatives considered**: A byte-by-byte wrap inside the aligned
word would differ from the integer pin for an address near the end of
a word. Masking first keeps the word inside data memory.
