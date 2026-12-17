# Contract: RSP texture rectangle

The program is written in the test. It multiplies 7 by 3, takes BEQL
because the product matches itself, and writes the mode word with SWL.
The rest of the list is the one-cycle texture rectangle. The end
address is 64. Source select is set. The program breaks.

The four texels are `0xF800`, `0x07C0`, `0x003E`, and `0xFFFF`.

After 1215 retired instructions and one blank, the first pixels are
red, green, blue, white, then clear. A second run retires 1215
instructions and presents the same pixels.

The list contains no triangle. The wave 024 image still retires 1127
instructions and presents 64 red pixels.
