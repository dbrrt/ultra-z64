# Contract: Video latch

The run loop advances the current line. When that line equals the
interrupt line, MI pending bit 3 sets. Later lines do not clear it.

A write to `0x04400010` clears bit 3. The value is discarded. The
current line stays where the run loop left it.

Cause bit 10 follows the masked pending bits, as wave 009 specified.

## Fixture

Interrupt line 2. Current line 2. The video mask is set. Publishing
sets pending bit 3 and Cause bit 10. Current line 3, published again,
leaves both set. A write of `0x04400010` clears both and leaves the
line at 3.
