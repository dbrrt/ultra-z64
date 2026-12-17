# Data model: Texture rectangle

## Rectangle

| Field | Constraint |
|-------|------------|
| opcode | `0x24`, or `0x25` when the axes are swapped. |
| mode | One cycle. The primitive rectangle stays opcode `0x36`. |
| step | Horizontal `0x1000` and vertical `0x0400`. Any other step writes nothing and stops the run. |
| texel | The nearest 16-bit texel. It replaces the pixel. |

## Row

The copy pin's four texels, in order: red, green, blue, white. The
next pixel is unchanged.
