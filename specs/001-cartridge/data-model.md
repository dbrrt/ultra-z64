# Data model: Cartridge image

## Cartridge image

| Field | Rule |
|-------|------|
| bytes | Caller's buffer. Restored in a new buffer the caller frees. |
| limit | Maximum accepted length. Default 64 MiB on the command. |
| order | `big`, `pair`, or `word`, from the first word. |

Validation: length at least 64 after the alignment check. Pair order
requires an even length. Word order requires a multiple of four. Over
the limit is an error.

## Header

Offsets are into the restored image.

| Offset | Size | Field |
|--------|------|-------|
| `0x00` | 4 | Bus bytes, big-endian word. |
| `0x04` | 4 | Clock word. |
| `0x08` | 4 | Entry word. |
| `0x0C` | 4 | SDK word. |
| `0x10` | 8 | Check bytes, uninterpreted. |
| `0x18` | 8 | Reserved. Not a header field this wave. |
| `0x20` | 20 | Title bytes. |
| `0x34` | 7 | Reserved. Not printed. |
| `0x3B` | 4 | Game code. |
| `0x3F` | 1 | Version. |

The header borrows no memory after the call returns. The title and the
game code are copied into the result.

## Command result

`ultra64 header` prints the lines in [contracts/header.md](./contracts/header.md)
and exits 0. A rejected image or an unknown command exits 1 and prints
one `ultra64:` line to standard error.
