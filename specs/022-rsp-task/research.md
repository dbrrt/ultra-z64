# Research: RSP task

## Decision: The main processor polls status

**Rationale**: The roadmap says the CPU writes the program, clears
halt, and waits for break. Status bit 0 clears halt, bit 8 sets
interrupt-on-break, and bit 1 is broke. A poll of that register waits
without reading the program counter, which stops the run if touched
while the RSP is going. One main instruction then retires one RSP
instruction, so the five-word program finishes inside the wait.

**Alternatives considered**: Calling the RSP directly would repeat the
wave 011 test and would not show the main processor starting the task.
A display list would belong to wave 024.

## Decision: Reuse the five scalar words

**Rationale**: The exit test is the wave 011 sum. The words are the
load of 2, the load of 3, the add, the store of 5, and break. A second
machine with the same program stores 5 again.

**Alternatives considered**: A new instruction sequence would no longer
be the scalar pin.
