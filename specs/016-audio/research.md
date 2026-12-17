# Research: Audio samples

## Decision: Finish the copy inside the length write

**Rationale**: The roadmap says a length write finishes the copy before
it returns, as the parallel interface does. The audio page's playback
clock, queued second buffer, and delayed page carry would keep samples
in progress after the write. This wave returns the bytes to the caller
instead of playing them, so busy and both full bits are clear when the
write returns. The interrupt bit is set on that same write: the page
fires it when a transfer starts, and here the start and the consumption
are the same store.

**Alternatives considered**: Stepping the sample counter from the video
clock would read a rate as time. The constitution forbids the wall
clock, and this wave defines time as the number of samples returned.
Queuing a second buffer would need a busy interval this wave does not
have.

## Decision: Report the periods beside the registers

**Rationale**: The audio page makes the sample period and the bit
period write-only. A read of either register, and of the address and
the control, returns the remaining length. The roadmap still wants the
rate stored and reported, so the caller reads the stored period and the
stored bit period from the interface. The registers themselves keep the
page's mirror. The period keeps bits 13:0. The bit period keeps bits
3:0. Neither value delays the copy.

**Alternatives considered**: Reading the period back through the
register would contradict the page. Dropping the stored value would
drop the roadmap's report.

## Decision: Force the low three bits clear, and refuse a range that does not fit

**Rationale**: The address register keeps bits 23:3, and the length
register keeps bits 17:3. A write of 131 copies 128 bytes. A write that
aligns to zero copies nothing and does not interrupt. A disabled
interface stores the length and does not copy. A copy that would read
past RDRAM, or that would not fit in the free bytes of the caller
buffer, writes none of those bytes and stops the run. The check happens
before any sample byte changes.

**Alternatives considered**: Rejecting a misaligned length, as the
parallel interface does, would fight the bits the audio page hardwires
to zero. Copying a prefix of an oversized transfer would pin a short
buffer the refusal story forbids.

## Decision: The caller buffer is borrowed

**Rationale**: The caller already owns the cartridge bytes and the
budget. The sample buffer is the same kind of loan. The library does
not allocate it and does not open a device. The command does not play
it. Finished samples occupy the front of the buffer, in order.

**Alternatives considered**: An allocated buffer inside the machine
would hide the bytes from the caller who has to provide them. Writing a
device node would leave the library.
