# Data model: Window

## Shown

The presented frame, scaled for the window. No new device.

| Field | Constraint |
|-------|------------|
| scale | `640 / width`, and at least 1. Width 8 gives 80. |
| width | Source width times `scale`. The rectangle is 640. |
| height | Source height times `scale`. The rectangle is 640. |
| pixel | Source pixel `(x / scale, y / scale)`. `(0, 0)` is red `(255, 0, 0)`. `(0, 80)` is green `(0, 255, 0)`. |

## Refusal

| Field | Constraint |
|-------|------------|
| empty | Width 0, height 0, or fewer pixels than `width * height`. Opens nothing. |
| line | `cannot open a window`, printed as `ultra64: cannot open a window` when the system is not macOS. |
