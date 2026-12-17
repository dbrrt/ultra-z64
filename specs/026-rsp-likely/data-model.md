# Data model: RSP likely branch

## Likely branch

| Field | Constraint |
|-------|------------|
| taken | The delay slot executes. |
| untaken | The delay slot is not executed. The program counter becomes the instruction after the slot. |
| nullify | Set only when the branch is likely and not taken. |

## Link

| Field | Constraint |
|-------|------------|
| forms | BLTZALL and BGEZALL, and the older BLTZAL and BGEZAL. |
| value | The address eight bytes after the branch, wrapped to 12 bits. Written when the branch retires, taken or not. |
