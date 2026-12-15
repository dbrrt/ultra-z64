# Data model: Exceptions

## Coprocessor 0

The contract lists the registers by their numbers. Each holds a 64-bit
value. The readable bits are those the manual defines for that
register. A write of a reserved bit stores zero for that bit when the
manual says the bit reads as zero.

PRId is constant `0x00000B22`.

## Exception frame

| Field | Rule |
|-------|------|
| code | The ExcCode from the contract. |
| restart | The faulting instruction, or the branch if the fault is in the slot. |
| delay | Set when the fault is in the slot. |
| vector | General vector, selected by the boot-vector bit. |

Taken only when the exception level and the error level are both clear,
except for the cases the manual says are taken anyway. This wave does
not generate those cases. A second exception while the level is set
stops the run.

## Count

Increments by one after an instruction retires, including a delay slot
that executed. A nullified likely slot does not increment Count,
because it did not retire. Compare is a 32-bit match against the low
half of Count.
