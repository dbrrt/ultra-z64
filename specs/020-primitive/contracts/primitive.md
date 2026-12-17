# Contract: Primitive color

One-cycle mode is `0x2F00000000000000`. The scissor and the 16-bit
color image are the fill pin's words. Primitive red is
`0x3A000000FF0000FF`. The rectangle is `0x3601C01C00000000`.

The presented frame is 64 pixels `(255, 0, 0, 0)`.

Primitive green is `0x3A00000000FF00FF`. The rectangle
`0x3600000000000000` covers the first pixel only. That pixel becomes
`(0, 255, 0, 0)`. The next pixel stays `(255, 0, 0, 0)`.

A one-cycle triangle `0x08` with primitive red writes no pixel.

The fill rectangle and the copy rectangle still match.
