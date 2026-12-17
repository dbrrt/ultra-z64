# Contract: RSP partial word

The address is the low 12 bits of data memory. The aligned word is
the four bytes at that address with the low two bits clear.

## Assemble

Bytes at the start of data memory: `AA 11 22 33 44 BB`.

LWL from address 1, then LWR from address 4, with the register
starting at 0, leaves `0x11223344`. A second run leaves the same word.
The LWR sees the register the LWL wrote.

## Store

The word `0x01020304` and the register `0xAABBCCDD`. SWL at address 1
leaves the bytes `01 AA BB CC`. The byte at address 4 stays `0x55`.

## Earlier pin

A misaligned word load of `11 22 33 44 55` at address 1 still reads
`0x22334455`.
