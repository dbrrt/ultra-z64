# Data model: Blend

## Blend

| Field | Constraint |
|-------|------------|
| enable | Mode bit 6. When clear, a one-cycle rectangle writes the primitive color and does not read the stored pixel. |
| memory | The 16-bit pixel already at that coordinate. Its 5-bit fields expand by repeating the top bits. Its alpha bit is ignored. |
| sum | Per channel, `(primitive + memory) >> 1`. The low bit is discarded. There is no dither and no coverage term. |
| stored | The sum packed to 5 bits per channel with the alpha bit clear. |

## Rectangle

The one-cycle rectangle from wave 020. A pixel outside it is not read
and is not written. No texel is sampled.
