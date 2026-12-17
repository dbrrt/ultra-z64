# Data model: Depth

## DepthImage

| Field | Constraint |
|-------|------------|
| set | Command `0x3E` stores the image. The address is the low 24 bits. The width is the low 10 bits of the next half plus one. |
| size | Bits 52:51. This wave compares only when the size is 16-bit. |
| value | One unsigned 16-bit depth per pixel, big-endian. The pin fills the image with `0xFFFF` before the first rectangle. |

## PrimitiveDepth

| Field | Constraint |
|-------|------------|
| depth | Command `0x2E`, bits 31:16. Depth 0, 1, and 2 are the pin's three values. |

## Compare

| Field | Constraint |
|-------|------------|
| enable | Mode bit 4. When clear, the rectangle does not read `DepthImage`. |
| update | Mode bit 5. When the compare passes, the new depth is stored. |
| pass | `depth` is strictly less than the stored value. An equal or greater value leaves the color and the depth unchanged. |
