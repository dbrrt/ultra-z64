# Contract: RSP likely branch

A taken likely branch runs the delay slot, then continues at the
target. An untaken one skips the slot. The next instruction is the
one after the slot. The skipped instruction does not run.

A branch or jump that does execute in a delay slot stops the run. The
destination it would have written is unchanged.

| Encoding | Instruction | Taken when |
|----------|-------------|------------|
| `0x14` | BEQL | The two registers are equal |
| `0x15` | BNEL | They differ |
| `0x16` | BLEZL | rs is signed and at most zero |
| `0x17` | BGTZL | rs is signed and greater than zero |
| regimm `0x02` | BLTZL | rs is signed and negative |
| regimm `0x03` | BGEZL | rs is signed and not negative |
| regimm `0x12` | BLTZALL | Same as BLTZL, and the link is written |
| regimm `0x13` | BGEZALL | Same as BGEZL, and the link is written |

## Fixture

A taken BEQL whose slot writes 7 leaves 7, then breaks. The run is not
stopped.

An untaken BEQL whose slot is a branch leaves that slot unexecuted.
The next instruction writes 9. The run is not stopped.

An untaken BLTZALL with a positive register leaves the link at 8 and
does not run the slot.

The wave 011 taken branch still writes 7.
