# Research: RSP texture rectangle

## Decision: The partial store writes the mode word

**Rationale**: The roadmap asks the program to use one multiply, one
likely branch, and one partial store, then paint. Writing the high
half of the mode word with SWL makes the partial store part of the
list. The multiply feeds the likely branch, which is taken, so its
slot runs. The retired count, measured from this image, is 1215.

**Alternatives considered**: A partial store into a scratch word would
satisfy the letter and leave the list built by ordinary stores. The
mode word keeps the new encoding on the path that paints. The texels
are placed past the program so the copy into memory does not cover them.
