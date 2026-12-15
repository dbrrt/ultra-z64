# Contract: Cartridge header

## Restored image

The library returns the big-endian bytes and the header. The command
prints:

```text
bus: 0xXXXXXXXX
clock: 0xXXXXXXXX
entry: 0xXXXXXXXX
sdk: 0xXXXXXXXX
check: 0xXXXXXXXXXXXXXXXX
title: <20 bytes, hex escapes for bytes outside 0x20-0x7E>
code: <4 characters, same escaping>
version: 0xXX
order: big|pair|word
bytes: <decimal length of the restored image>
```

Words are eight uppercase hex digits. The check field is sixteen
uppercase hex digits. `order` names the layout that was detected, not
the file extension.

## Fixture

The big-endian fixture is 64 bytes:

| Offset | Bytes |
|--------|-------|
| `0x00` | `80 37 12 40` |
| `0x04` | `00 00 00 0F` |
| `0x08` | `80 00 04 00` |
| `0x0C` | `00 00 00 00` |
| `0x10` | `00 00 00 00 00 00 00 00` |
| `0x20` | `HOMEBREW` followed by 12 spaces (`0x20`) |
| `0x3B` | `4E 45 44 45` (`NEDE`) |
| `0x3F` | `00` |
| every other byte | `00` |

The pair-swapped fixture swaps each 16-bit unit of that image. The
word-swapped fixture reverses each 32-bit word. All three report:

```text
bus: 0x80371240
clock: 0x0000000F
entry: 0x80000400
sdk: 0x00000000
check: 0x0000000000000000
title: HOMEBREW            
code: NEDE
version: 0x00
order: big|pair|word
bytes: 64
```

`title` is `HOMEBREW` plus 12 spaces. `order` is `big`, `pair`, or
`word` for the three calls. The command test uses the big-endian bytes
and expects `order: big`.

## Errors

| Condition | Result |
|-----------|--------|
| Fewer than 64 bytes | Error, no header |
| Pair order, odd length | Error, no header |
| Word order, length not a multiple of 4 | Error, no header |
| Length above the limit | Error, no header |
| Command other than `header` | Exit 1, one `ultra64:` line |
| Missing path | Exit 1, one `ultra64:` line |

`--version` prints `ultra64 0.0.0` and exits 0. `--help` prints the
`header` usage and exits 0.
