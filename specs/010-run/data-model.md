# Data model: Run

## Request

| Field | Rule |
|-------|------|
| image | Restored cartridge. |
| identity | Passed to boot. The fixture uses homebrew. |
| video | NTSC unless the caller says otherwise. |
| memory | 4 or 8 MiB. The fixture uses 4. |
| sample | Four ports, from wave 008. |
| blanks | Stop after this many line wraps. Zero means do not use blanks. |
| instructions | Stop after this many retired instructions. Zero means do not use the cap. |

Both budgets zero is an error. If both are set, the first one reached
wins.

## Result

| Field | Rule |
|-------|------|
| frame | The last present at a blank. Empty if no blank happened. |
| retired | How many instructions completed. |
| blanks | How many wraps happened. |

## Line

`line_count` increments when `retired` crosses a multiple of 32. The
visible current-line register is that count modulo the vertical sync
register, which must be non-zero or the run errors at the first
increment.
