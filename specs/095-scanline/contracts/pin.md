# Contract: Scanline

A vsync of 525 or 625 takes 1488 retired instructions per line. A vsync of 32 or 0 stays at 32. The first store of vsync 525 sets the current line to 262, and a second store of 525 leaves that line. A store of vsync 32 leaves the line at 0.

The wave 010 rectangle still retires 1127 instructions.
