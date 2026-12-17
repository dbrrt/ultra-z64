# Data model: DP sync

## Sync

| Field | Constraint |
|-------|------------|
| pipe | Command `0x27`. Clears `busy`. Does not set `interrupt`. |
| full | Command `0x29`. Clears `busy` and sets `interrupt`. |
| busy | Status bit 5. Set by any command other than `pipe` or `full`. The last command in the list wins. Clear when the end write of a sync returns. |
| interrupt | MIPS-interface pending bit 5. Set only by `full`. |
