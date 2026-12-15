# Contract: Physical bus

## Endianness

A store of the word `0x01020304` at physical 0 writes `01 02 03 04`.
A store of the halfword `0xABCD` at physical 0 writes `AB CD`.
A store of the byte `0x7F` at physical 0 writes `7F` and leaves the
other bytes unchanged.
A store of the doubleword `0x0102030405060708` at physical 0 writes
those eight bytes in that order.

## Alignment

The address must be divisible by the width. Otherwise the call is an
error and memory is unchanged. The CPU wave is what raises an address
exception for this case. This contract is the bus call itself.

## Window

| Physical | Access |
|----------|--------|
| `0x00000000` .. size−1 | Read and write |
| `0x10000000` .. `0x10000000`+length−1 | Read. Write is an error. |
| `0x04900000` | Error. This pin stays an error. |

kseg1 address `0xB0000000` loads the same word as physical `0x10000000`.

## Sizes

Accepted RDRAM sizes are `0x400000` and `0x800000`. Physical `0x400000`
is a legal byte on the 8 MiB machine and an error on the 4 MiB machine.

## Errors

The error value includes the physical address that missed. A store that
errors does not write a partial width.
