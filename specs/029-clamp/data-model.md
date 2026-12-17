# Data model: Clamp

## Edge

| Field | Constraint |
|-------|------------|
| sl, tl, sh, th | The 10.2 fields from Set Tile Size. The integer edge is the field divided by 4. |
| order | The high edge is at least the low edge. Otherwise the sample is refused. |

## Clamp

| Field | Constraint |
|-------|------------|
| enable | Clamp on s, on t, or on both. Mask and shift are 0. Mirror is clear. |
| sample | A coordinate outside the edge becomes the nearer edge. |
| refused | Mirror, a nonzero mask, a nonzero shift, or perspective. No pixel is written. |
