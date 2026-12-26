# Contract: Cartridge save

## Selection

| Caller kind | Meaning |
|-------------|---------|
| `0x00` | Use the header byte. |
| `0x01` | EEPROM. 512 bytes. |
| `0x02` | SRAM. 32768 bytes. |
| `0x03` | Flash. 131072 bytes. |
| any other | Error. The slice is unchanged. No window is mapped. |

The header byte is image offset `0x18`. It uses the same codes, and a
missing byte is `0x00`. Header `0x00` is no save and the slice must be
empty. A wrong length is an error and the slice is unchanged.

No save is mapped until the caller attaches one. Physical `0x08000000`
stays unmapped until SRAM or Flash is attached.

## EEPROM

Joybus, when the attached kind is EEPROM.

| Command | Send | Receive | Effect |
|---------|------|---------|--------|
| `0x04` | 2 | 8 | Read one block. The byte after the command is the block, `0` through `63`. The next 8 bytes are the block. |
| `0x05` | 10 | 1 | Write one block. The byte after the command is the block, then 8 data bytes. The response byte is `0x00`. |

A block of 64 or a mismatched length sets bit `0x40` on the receive
count and writes no save byte. When the kind is not EEPROM, these
command bytes keep the controller-wave result.

## SRAM

Physical `0x08000000` for 32768 bytes. Big-endian. A store of `0xA5`
at the first byte loads back as `0xA5`. The next byte is unchanged.

## Flash

Physical `0x08000000` for 131072 bytes. A word store of a command at
`0x08010000`:

| Word | Effect |
|------|--------|
| `0xF0000000` | Read mode. |
| `0xE1000000`, `0xD2000000` | Status mode. The first word reads `0x11118001`, or the result of the last program or erase. A DMA reads the chip identity `0x11118001`, `0x00C2001D`. |
| `0xB4000000` | Announces a page program. The page buffer fills next. No save byte changes. |
| `0xA5000000` plus a 16-bit page | Copies the 128-byte page buffer to `page * 128`, or copies nothing when the page does not fit. Status mode, first word `0x11118004`. |
| `0x4B000000` plus a 16-bit page | Selects the 16384-byte sector that holds the page. |
| `0x3C000000` | Selects the whole chip. |
| `0x78000000` | Fills the selection with `0xFF`. Status mode, first word `0x11118008`. |
| any other | No save byte changes. |

Every other store in the window writes the page buffer and does not
change the save. Attach starts in read mode.

## Fixture

EEPROM block 0 is written with first byte `0xA5` and the other seven
bytes `0x00`. The matching read returns those eight bytes.

SRAM address `0x08000000` is stored as `0xA5` and loads back as `0xA5`.
The next byte is unchanged. A second attach of the same slice still
returns `0xA5`.

Flash page 0 is programmed after a byte store of `0xA5` at
`0x08000000`, with commands `0xB4000000`, `0xA5000000`, and
`0xF0000000`. The first byte then loads as `0xA5`.

Kind `0x04` over a slice of `0x11` changes no byte.
