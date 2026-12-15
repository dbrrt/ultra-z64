# Contract: PI, SI, and joybus

## PI registers, base `0x04600000`

| Offset | Name | Write |
|--------|------|-------|
| `0x00` | DRAM address | Stored. |
| `0x04` | Cartridge address | Stored. |
| `0x08` | Read length | Starts RDRAM → cartridge bus. |
| `0x0C` | Write length | Starts cartridge bus → RDRAM. |
| `0x10` | Status | Bit 0 busy, bit 1 IO busy, bit 2 error, bit 3 finish. Write bit 1 clears finish. |
| `0x14` | Domain 1 latency | Header byte `0x03`. |
| `0x18` | Domain 1 pulse width | Header byte `0x02`. |
| `0x1C` | Domain 1 page size and release | Header byte `0x01`. |

A transfer that would read or write outside the source or the
destination sets the error bit and copies nothing. A read-length aimed
at the ROM window sets the error bit, because that window is not
writable. A write-length from the ROM window copies.

Busy is clear by the time the store that started the transfer returns.
The finish bit stays set until the program clears it.

## SI registers, base `0x04800000`

| Offset | Name |
|--------|------|
| `0x00` | DRAM address |
| `0x04` | Write starts a 64-byte copy from PIF RAM to RDRAM |
| `0x10` | Write starts a 64-byte copy from RDRAM to PIF RAM |
| `0x18` | Status. Bit 0 busy, bit 12 interrupt/finish. |

Both copies are exactly 64 bytes. The DRAM address must be 4-byte
aligned or the copy errors.

## PIF windows

| Physical | Behavior |
|----------|----------|
| `0x1FC00000`–`0x1FC007BF` | Reads return 0. Writes error. |
| `0x1FC007C0`–`0x1FC007FF` | RAM. |

## Joybus block

Channels are packed from the start of the 64 bytes:

| Byte | Meaning |
|------|---------|
| `0x00` | Skip. |
| `0xFE` | End of the list. |
| `0xFF` | Padding. |
| other `t` | Send `t` bytes, then the next byte is the receive count `r`, then `t` command bytes, then `r` response bytes. |

Byte 63 equal to `0x01` runs the block and then reads back as `0x00`.

A present controller:

| Command | Response |
|---------|----------|
| `0x00` status | `0x05`, `0x00`, `0x00` (controller, no pak) |
| `0x01` read | buttons high, buttons low, stick x, stick y |

An absent channel sets bit 7 of its receive-count byte and writes no
response. A command other than `0x00` or `0x01` on a present controller
sets bit 6 of the receive-count byte (device error) and writes no
response.

## Buttons

Bit 15 A, 14 B, 13 Z, 12 Start, 11 D-up, 10 D-down, 9 D-left, 8
D-right, 5 L, 4 R, 3 C-up, 2 C-down, 1 C-left, 0 C-right. Bits 7 and 6
are zero.

## Fixture

Copy 32 bytes from cartridge `0x10000000` to RDRAM `0x00001000` by
writing length 31. The bytes match the image. A second transfer with
DRAM address `0x00001004` errors. A joybus block with command `0x01`
and port 1 buttons `0x8000`, stick `20` and `-10`, returns `80 00 14 F6`.
Port 2 absent sets bit 7 of its receive count.
