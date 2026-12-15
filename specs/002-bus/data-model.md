# Data model: Physical bus

## Machine

| Field | Rule |
|-------|------|
| rdram | 4 MiB or 8 MiB, zeroed at creation. |
| cart | Restored image from wave 001. Read only. |
| size | `0x400000` or `0x800000`. |

Creation fails for any other size.

## Access

| Field | Rule |
|-------|------|
| width | 1, 2, 4, or 8. |
| address | Virtual, or physical when the caller already translated. |
| value | The stored or loaded integer, big-endian in memory. |

An access is one call. It either completes or leaves RDRAM and the
cartridge unchanged.

## Translation

| Virtual range | Physical |
|---------------|----------|
| `0x80000000`–`0x9FFFFFFF` | address with the top three bits clear |
| `0xA0000000`–`0xBFFFFFFF` | address with the top three bits clear |
| anything else | error, until wave 005 |

Physical hits:

| Range | Region |
|-------|--------|
| `0x00000000` for `size` bytes | RDRAM |
| `0x10000000` for `cart.len` bytes | Cartridge, reads only |
| anything else | error naming the physical address |
