# Data model: Cartridge save

## Selection

One attach. A failure leaves `Save.bytes` and the previous attachment
unchanged.

| Field | Constraint |
|-------|------------|
| kind | `0x00` reads `header`. `0x01` is EEPROM, `0x02` is SRAM, `0x03` is Flash. Any other value fails before a save byte changes. A named `0x01`, `0x02`, or `0x03` ignores `header`. |
| header | The byte at image offset `0x18`. A missing byte is `0x00`. `0x00` is no save, `0x01` is EEPROM, `0x02` is SRAM, `0x03` is Flash. Any other value fails before a save byte changes. |

## Save

Borrowed from the caller.

| Field | Constraint |
|-------|------------|
| bytes | Length 0 for no save, 512 for EEPROM, 32768 for SRAM, and 131072 for Flash. Any other length fails before a byte in the slice changes. |

## Eeprom

Used only when the attached kind is EEPROM.

| Field | Constraint |
|-------|------------|
| block | `0` through `63`. Each block is the 8 bytes at `block * 8`. Command `0x04` with send 2 and receive 8 copies the block out. Command `0x05` with send 10 and receive 1 copies 8 bytes in and answers `0x00`. A block of 64 or any other length sets the device-error bit and writes no byte. |

## Sram

Used only when the attached kind is SRAM.

| Field | Constraint |
|-------|------------|
| address | Physical `0x08000000` for 32768 bytes. Widths are 1, 2, 4, and 8, naturally aligned, big-endian. A store is visible to a load. An address outside the window is unmapped. |

## Flash

Used only when the attached kind is Flash. Attach starts in read mode,
with page 0 and a zero page buffer.

| Field | Constraint |
|-------|------------|
| mode | `read` or `status`. `0xF0000000` selects read. `0xE1000000` selects status. Status reads of the first word return `0x11118001`. Any other status read returns 0. Status reads do not change `Save.bytes`. |
| page | The low 16 bits of command `0xA5000000`. Program is command `0xB4000000`. The byte offset is `page * 128`. A page that does not fit in `Save.bytes` copies nothing. |
| buffer | 128 bytes. Every store in `0x08000000` through `0x0801FFFF`, except a word store at `0x08010000`, writes this buffer at the low 7 bits of the offset and does not change `Save.bytes`. Program copies all 128 bytes. |

## Interrupt line

This wave adds none. A save access does not set a pending bit and does
not advance the timer.
