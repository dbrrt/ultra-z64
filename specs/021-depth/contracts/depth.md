# Contract: Depth

The mode word is `0x2F00000000000030` (one-cycle, compare, update).
The depth image is `0x3E10000700002000`. The color image and the
scissor are the fill pin's. The rectangle is `0x3601C01C00000000`.

The depth image starts at `0xFFFF`.

| First draw | Second draw | Pixel | Depth |
|------------|-------------|-------|-------|
| red at depth 1 | green at depth 2 | red `(255, 0, 0, 0)` | 1 |
| red at depth 1 | green at depth 0 | green `(0, 255, 0, 0)` | 0 |
| red at depth 1 | green at depth 1 | red `(255, 0, 0, 0)` | 1 |

Red is `0x3A000000FF0000FF`. Green is `0x3A00000000FF00FF`. Depth 1 is
`0x2E00000000010000`. Depth 2 is `0x2E00000000020000`. Depth 0 is
`0x2E00000000000000`.

The wave 020 list, whose mode does not set the compare, is still 64
red pixels.
