# Research: RSP frame

## Decision: Build the list in RSP data memory

**Rationale**: A scalar store uses the low 12 bits of the address and
always writes data memory. The display processor already accepts a
list from that memory when the source select is set. The five fill
commands are 40 bytes. Start 0 and end 40 cover them. The color image
stays at main-memory `0x1000`, which is the origin the video interface
presents.

**Alternatives considered**: Asking the RSP to store the list in main
memory would not reach main memory. A triangle would leave the
instructions this wave is allowed to use.

## Decision: The CPU copies the program, then waits for one blank

**Rationale**: The exit test is a presented frame after a pinned
instruction count and one blank. The main processor writes the 28 RSP
words, clears halt with status value 1, programs the 8 by 8 frame, and
then branches to itself. The blank falls on retired instruction 1127.
A second launch of the same bytes matches.

**Alternatives considered**: Running the RSP without the video blank
would not present a frame. Handing the list to the display processor
from the test would skip the RSP.
