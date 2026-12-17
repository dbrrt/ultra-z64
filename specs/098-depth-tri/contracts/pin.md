# Contract: Depth triangle

A depth triangle whose top coordinate is in the low half of the first word paints the same four texels as the earlier one-cycle triangle: red, green, blue, and white. A second run matches. The byte after that image stays `0x5E`.

A window run that was not given an instruction count is not stopped by the two-million-instruction default. A run that writes a file and was not given an instruction count still stops at two million.

The earlier one-cycle triangle, the 65-pixel refusal, and the depth triangle that uses the old header still match. The test does not open a window.
