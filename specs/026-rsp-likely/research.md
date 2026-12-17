# Research: RSP likely branch

## Decision: Nullify the slot instead of executing it

**Rationale**: An untaken likely branch must not run a slot that would
stop the run. The slot is still one retired instruction, matching the
integer core's likely branch, so the count stays reproducible. The
link forms write the link at the branch, before the slot is skipped.

**Alternatives considered**: Executing the slot and discarding its
result would still stop on a branch in that slot. Leaving the slot
out of the retired count would change the instruction count a later
frame pins.
