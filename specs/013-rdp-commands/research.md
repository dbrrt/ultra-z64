# Research: RDP Commands

## Decision: Record commands, draw nothing

**Rationale**: The roadmap names this wave as a trace with no pixels.
Wave 014 paints fill and copy rectangles from the trace. Recording the
opcode and every word keeps that later wave from inventing a second
decoder.

**Alternatives considered**: Painting the fixture rectangle now would
take work the roadmap assigned to wave 014. Dropping the triangle words
would make wave 015 re-read the list.

## Decision: The transfer finishes inside the end write

**Rationale**: The interface page describes a queue and a pending
second transfer. This player already finishes the other copies inside
the store, so two calls with the same bytes match and the busy flags
read clear when the write returns. The pending-end flag stays clear
because nothing is still running.

**Alternatives considered**: A cycle-timed queue needs the clock this
constitution does not allow the library to read.

## Decision: Preflight the list, then commit

**Rationale**: A short command or an address outside the selected
memory must add nothing from that transfer. Checking the length and
the addresses first, and appending only after the check passes, is
that rule.

**Alternatives considered**: Appending until the bad command would
leave a partial list that a later wave might paint.

## Decision: Command length comes from the opcode

**Rationale**: The commands page gives every 6-bit opcode a meaning.
No-operation opcodes are one word. Texture rectangles are two words.
A triangle is four words plus eight when shaded, eight when textured,
and two when depth is enabled, in that order.

**Alternatives considered**: Treating every opcode as one word would
swallow the following command as triangle data.

## Decision: Activity counters stay zero

**Rationale**: The interface page defines them as counts of RCP
cycles. This wave has no such clock. Resetting them still leaves zero.

**Alternatives considered**: Inventing a count from the number of
commands would claim a timing the page does not define.

## Decision: The mode write clears the display interrupt

**Rationale**: The MIPS interface page puts ClearDP at bit 11 of the
mode write. Full sync sets pending bit 5. The mode word is still
stored, which is what wave 009 required of that register.
