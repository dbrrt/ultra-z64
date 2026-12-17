# Contract: DP sync

| Command | Busy after the write | DP interrupt |
|---------|----------------------|--------------|
| `0x37` fill color, or any command other than the two syncs | set | unchanged |
| `0x27` pipe sync | clear | unchanged |
| `0x29` full sync | clear | set |

The fill rectangle is still 64 pixels of red `(255, 0, 0, 0)`. Count
is unchanged. A list in data memory is still accepted.
