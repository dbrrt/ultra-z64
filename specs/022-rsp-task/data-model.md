# Data model: RSP task

## Task

| Field | Constraint |
|-------|------------|
| left | The word at data-memory offset 0. The pin writes 2. |
| right | The word at data-memory offset 4. The pin writes 3. |
| code | Five words at the start of instruction memory: `0x8C010000`, `0x8C020004`, `0x00221821`, `0xAC030008`, `0x0000000D`. |
| sum | The word at data-memory offset 8. After break it is 5. |

## Break

| Field | Constraint |
|-------|------------|
| start | A status write of `0x101` clears halt and sets interrupt-on-break. The RSP is halted until that write. |
| broke | Status bit 1. The wait reads status until this bit is set. |
| interrupt | MIPS-interface pending bit 0. Set when break runs with interrupt-on-break. |
| halted | Set by break. The main processor is not stopped. |

## Display

No command is traced. The display-processor list stays empty.
