# Research: DP sync

## Decision: Clear busy on both syncs, and interrupt only on full sync

**Rationale**: The roadmap says both syncs finish before the write
returns and busy reads clear. Full sync is the one that raises the DP
interrupt. A fill-color command is not a sync, so busy stays set until
a later sync. The last command in the list decides busy.

**Alternatives considered**: Leaving pipe sync busy would make a wait
for bit 5 hang after a pipe sync. A timer for the busy interval would
read the wall clock, which the constitution forbids.
