# Data model: Video

## Video registers

| Field | Rule |
|-------|------|
| control | Pixel size in bits 1:0. Other bits stored and ignored. |
| origin | Physical address, 8-byte aligned. |
| width | Pixels per line. |
| interrupt | Line that sets the video bit. |
| current | Line a test writes, or that wave 010 advances. |
| v_video | Start in bits 25:16, end in bits 9:0. |
| x_scale, y_scale | Low 12 bits must be `0x400`. Offsets zero. |

## Frame

| Field | Rule |
|-------|------|
| width | The width register. |
| height | `(end - start) / 2`. |
| pixels | Eight-bit red, green, blue, alpha, in that order. |

An empty frame has width 0, height 0, and no pixels. Pixel size 0
returns that.

## MI

| Field | Rule |
|-------|------|
| pending | One bit per device: SP, SI, AI, VI, PI, DP. |
| mask | The same bit positions. |
| version | Reads `0x02020102`. |

A mask write uses pairs of bits: bit 0 clears and bit 1 sets SP, then
SI, AI, VI, PI, DP, as the contract lists.
