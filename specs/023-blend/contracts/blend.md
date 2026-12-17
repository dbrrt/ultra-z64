# Contract: Blend

The color image starts as the unblended primitive green rectangle.
Green is `0x3A00000000FF00FF` and presents as `(0, 255, 0, 0)`.

The blend mode word is `0x2F00000000000040`. Primitive red is
`0x3A000000FF0000FF`. The rectangle is `0x3601C01C00000000`.

Each covered pixel then presents `(123, 123, 0, 0)`. A second run of
the same lists matches.

The one-pixel rectangle `0x3600000000000000` changes only the first
pixel to `(123, 123, 0, 0)`. The next pixel stays `(0, 255, 0, 0)`.

The equation, per channel, is `(primitive + expanded memory) >> 1`.
The result is packed with the alpha bit clear. No texel is read.

With mode bit 6 clear, the wave 020 rectangle is still 64 pixels of
`(255, 0, 0, 0)`.
