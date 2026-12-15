# Data model: TLB

## Entry

| Field | Rule |
|-------|------|
| mask | One of the page masks in the contract. |
| vpn | Virtual page, shifted to the mask. |
| asid | Address-space id, ignored when global is set. |
| global | Set when both physical sides set their global bit. |
| even | Physical page, valid, dirty, cache attribute. |
| odd | The other half of the pair. |

A pair covers two neighboring pages of the masked size.

## Lookup

| Input | Output |
|-------|--------|
| Virtual address, asid, load or store, mode | Physical address, or a miss, invalid, modification, or address error. |

User mode rejects kernel virtual addresses before lookup.

## Random

An integer in `Wired` through 31 inclusive. A random write uses it as
the index and then the next retired instruction decrements it.
