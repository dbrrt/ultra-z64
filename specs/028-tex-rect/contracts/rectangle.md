# Contract: Texture rectangle

One-cycle mode. The list is the scissor through x 7 and y below 1,
the 16-bit image, the texture image of width 4 at `0x800`, the plain
16-bit tile, Load Block of four texels, and this rectangle:

| Word | Value |
|------|-------|
| 0 | `0x2400C00000000000` |
| 1 | `0x0000000010000400` |

The mode word is `0x2F00000000000000`.

The four texels at `0x800` are `0xF800`, `0x07C0`, `0x003E`, and
`0xFFFF`. The presented row is red, green, blue, white, then clear.
A second run matches.

A horizontal step of `0x2000` writes nothing and stops the run. The
first pixel stays whatever it was.

The copy rectangle still shows the same four texels.
