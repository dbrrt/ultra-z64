# Data model: RSP partial word

## Partial load

| Field | Constraint |
|-------|------------|
| address | The low 12 bits of the effective address. |
| aligned | That address with the low two bits clear. |
| merge | LWL fills from the addressed byte toward the most-significant end. LWR fills toward the least-significant end. Bytes outside the merge stay in the register. |

## Partial store

| Field | Constraint |
|-------|------------|
| covered | SWL and SWR write the mirror of the load merge. |
| uncovered | Bytes of the aligned word outside the merge stay. Bytes outside that word stay. |
