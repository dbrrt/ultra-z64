# Data model: RSP texture rectangle

## Program

| Field | Constraint |
|-------|------------|
| multiply | One signed multiply. Its result selects the likely branch. |
| branch | One taken likely branch. The slot runs. |
| partial | One SWL. It writes the high half of the one-cycle mode word. |
| list | The wave 028 rectangle, 64 bytes, read from data memory. |

## Frame

| Field | Constraint |
|-------|------------|
| retired | 1215 instructions at the first blank. |
| row | Red, green, blue, white, then clear. |
| rest | The wave 024 image still retires 1127 and presents 64 red pixels. |
