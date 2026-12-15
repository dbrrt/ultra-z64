# Research: Exceptions

## Decision: Retail revision 2.2

- **Decision**: PRId reads `0x00000B22`. Writes are ignored.
- **Rationale**: n64brew's VR4300 page says later retail units report
  implementation `0x0B` and revision `0x22`. One identity keeps the pin
  stable. The iQue revision `0x40` is unscheduled.
- **Alternatives considered**: Reporting `0x0B10` for early units. Either
  is a real board. The model picks the later retail id and stays there.

## Decision: Reset Status and Config

- **Decision**: A reset machine sets Status to `0x00400004` (boot vector
  and error level) and Config to `0x7006E463`.
- **Rationale**: `0x00400004` is BEV and ERL, which is the cold state
  before boot. `0x7006E463` is the big-endian Config value IPL leaves
  and that later software reads back, including K0 equal to 3. Wave 007
  replaces Status with the post-boot value `0x34000000`.
- **Alternatives considered**: Starting Status at the post-boot value.
  Tests of the boot vector would then need an extra write before they
  could see BEV.

## Decision: Unknown device access stays an error

- **Decision**: An address the bus does not map stops the run with the
  bus error from wave 002. It does not raise a bus-error exception.
- **Rationale**: Principle III says an unknown address is an error.
  Raising a bus-error exception would let a handler continue, which is
  the zero-and-continue failure under another name. Alignment failures
  are different: the address is in a mapped region, and the manual
  defines an address-error exception.
- **Alternatives considered**: Raising the instruction or data bus error
  code. Those codes are listed as not raised.

## Decision: Timer bit is IP7

- **Decision**: Compare sets Cause bit 15. The interrupt is taken when
  Status bit 15, Status bit 0, and the exception levels allow it.
- **Rationale**: IP7 is the VR4300 timer. The RCP interrupt line arrives
  with the video wave and uses a different bit.
- **Alternatives considered**: Tying the timer to the RCP line. That
  merges two devices the board keeps separate.
