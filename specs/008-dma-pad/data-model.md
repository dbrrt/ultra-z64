# Data model: DMA and controllers

## PI

| Field | Rule |
|-------|------|
| dram | RDRAM address, low bit forced clear on write. |
| cart | Cartridge-bus address, low bit forced clear on write. |
| busy | Set while a transfer is being checked. Clear when it finishes or errors. |
| finish | Set when a transfer completes. A status write clears it. |
| domain1 | Three timing bytes from header offsets `0x01`, `0x02`, and `0x03`. |

## Port

| Field | Rule |
|-------|------|
| present | When clear, the channel gets the no-device bit. |
| buttons | The 16 bits in the contract. |
| x, y | Signed stick, −128 to 127. |

The machine holds four ports. The default is port 1 present, buttons
zero, stick zero, and the other ports absent.

## PIF RAM

64 bytes. Byte 63 equal to 1 asks for a joybus pass. After the pass it
reads as 0.
