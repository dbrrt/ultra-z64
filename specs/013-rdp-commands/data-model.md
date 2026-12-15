# Data model: RDP commands

## CommandPort

| Field | Constraint |
|-------|------------|
| start | Bits 23:3. The low three bits stay zero. A write sets start_pending. A read returns the last written value. |
| end | Bits 23:3. Exclusive. The low three bits stay zero. |
| current | Bits 23:3. After a successful read, equal to end. Starts at zero. |
| xbus | Starts false. False selects main memory. True selects data memory. |
| freeze | Starts false. While true, an end write stores end and does not read. |
| flush | Starts false. While true, an end write sets current to end and does not read. |
| start_pending | Starts false. Set by a start write. Cleared by a successful read or a flush. |
| pipe_busy | Starts false. Set when a list is read. Cleared when a full sync is recorded. A later command in the same list sets it again. |

Status read bits: 0 source select, 1 freeze, 2 flush, 5 pipe, 10 start pending. Command-busy, transfer-busy, and the pending-end flag read zero after the write returns.

## Trace

| Field | Constraint |
|-------|------------|
| commands | Ordered. Each entry has an opcode of 6 bits, an index into the word list, and a word count. Starts empty. |
| words | The command words, in order, big-endian as read from the source. |

A failed transfer appends neither commands nor words.

## Command length

| Opcode | Words |
|--------|-------|
| `0x08`–`0x0F` | 4, plus 8 if bit 2 of the opcode is set, plus 8 if bit 1 is set, plus 2 if bit 0 is set |
| `0x24`, `0x25` | 2 |
| every other 6-bit opcode | 1 |

## SpanTest

| Field | Constraint |
|-------|------------|
| words | Four stored words at `0x04200000`, `0x04200004`, `0x04200008`, and `0x0420000C`. A write stores the word. A read returns it. No test runs. |

## DisplayInterrupt

| Field | Constraint |
|-------|------------|
| pending | Bit 5. A full sync sets it. Mode write bit 11 clears it. |
