# Contract: TLB

## Instructions

| Instruction | Effect |
|-------------|--------|
| TLBR | Copy entry `Index` into PageMask, EntryHi, EntryLo0, EntryLo1. |
| TLBWI | Write those registers into entry `Index`. Index must be 0–31. |
| TLBWR | Write them into entry `Random`. |
| TLBP | Set Index to the matching entry, or set the probe-failure bit. |

A TLB write whose page mask is not in the table below stops the run.

## Page masks

| Mask | Page |
|------|------|
| `0x0000` | 4 KiB |
| `0x0003` | 16 KiB |
| `0x000F` | 64 KiB |
| `0x003F` | 256 KiB |
| `0x00FF` | 1 MiB |
| `0x03FF` | 4 MiB |
| `0x0FFF` | 16 MiB |

The mask is stored in the PageMask field as the manual shifts it.

## Segments

| Virtual | Translation |
|---------|-------------|
| kseg0, kseg1 | Direct, top three bits clear. Not a TLB access. |
| kuseg `0x00000000`–`0x7FFFFFFF` | TLB. |
| kseg2/kseg3 `0xC0000000`–`0xFFFFFFFF` | TLB. |
| xkphys, kernel 64-bit bit set | Physical bits 31:0. Bits 58:32 must be zero. |

## Exceptions

| Situation | Code | Vector when EXL is clear |
|-----------|------|--------------------------|
| No match | TLBL or TLBS | `0x80000000`, or `0x80000080` for a 64-bit miss |
| Match, valid clear | TLBL or TLBS | General vector |
| Store, dirty clear | Mod | General vector |
| User mode, kernel address | AdEL or AdES | General vector |

TLBL is 2. TLBS is 3. Mod is 1. When the exception level is set, every
row uses the general vector. The boot-vector bit moves these the same
way it moves the general vector: refill `0xBFC00200`, extended
`0xBFC00280`, general `0xBFC00380`.

## Global and Random

An entry is global when both sides were written with the global bit
set. Random decrements from 31 and does not go below Wired. Wired is
masked to 0–31. A write of Wired above 31 stops.

## Fixture

Map a 4 KiB page, miss a different page, store to a clean page, and
load `0x80000000` in user mode. Each handler records the program
counter it was entered at. The wave 003 program is not modified.
