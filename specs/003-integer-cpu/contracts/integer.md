# Contract: Integer instructions

Encodings not listed here stop the run. The destination is unchanged.
Coprocessor encodings stop. Wave 004 replaces the stops it names with
exceptions, except a branch in a delay slot, which keeps stopping.

## SPECIAL (opcode 0)

| Function | Instruction | Function | Instruction |
|----------|-------------|----------|-------------|
| `0x00` | SLL | `0x02` | SRL |
| `0x03` | SRA | `0x04` | SLLV |
| `0x06` | SRLV | `0x07` | SRAV |
| `0x08` | JR | `0x09` | JALR |
| `0x0C` | SYSCALL, stops | `0x0D` | BREAK, stops |
| `0x0F` | SYNC, retires, no effect | `0x10` | MFHI |
| `0x11` | MTHI | `0x12` | MFLO |
| `0x13` | MTLO | `0x14` | DSLLV |
| `0x16` | DSRLV | `0x17` | DSRAV |
| `0x18` | MULT | `0x19` | MULTU |
| `0x1A` | DIV | `0x1B` | DIVU |
| `0x1C` | DMULT | `0x1D` | DMULTU |
| `0x1E` | DDIV | `0x1F` | DDIVU |
| `0x20` | ADD | `0x21` | ADDU |
| `0x22` | SUB | `0x23` | SUBU |
| `0x24` | AND | `0x25` | OR |
| `0x26` | XOR | `0x27` | NOR |
| `0x2A` | SLT | `0x2B` | SLTU |
| `0x2C` | DADD | `0x2D` | DADDU |
| `0x2E` | DSUB | `0x2F` | DSUBU |
| `0x30` | TGE, stops if taken | `0x31` | TGEU, stops if taken |
| `0x32` | TLT, stops if taken | `0x33` | TLTU, stops if taken |
| `0x34` | TEQ, stops if taken | `0x36` | TNE, stops if taken |
| `0x38` | DSLL | `0x3A` | DSRL |
| `0x3B` | DSRA | `0x3C` | DSLL32 |
| `0x3E` | DSRL32 | `0x3F` | DSRA32 |

A trap that is not taken retires and changes nothing. Function `0x01`
and the other missing functions stop.

## REGIMM (opcode 1)

BLTZ, BGEZ, BLTZL, BGEZL, BLTZAL, BGEZAL, BLTZALL, BGEZALL.
TGEI, TGEIU, TLTI, TLTIU, TEQI, TNEI: stop when the condition is true,
retire with no effect when it is false.

## Other opcodes

| Opcode | Instruction | Opcode | Instruction |
|--------|-------------|--------|-------------|
| `0x02` | J | `0x03` | JAL |
| `0x04` | BEQ | `0x05` | BNE |
| `0x06` | BLEZ | `0x07` | BGTZ |
| `0x08` | ADDI | `0x09` | ADDIU |
| `0x0A` | SLTI | `0x0B` | SLTIU |
| `0x0C` | ANDI | `0x0D` | ORI |
| `0x0E` | XORI | `0x0F` | LUI |
| `0x14` | BEQL | `0x15` | BNEL |
| `0x16` | BLEZL | `0x17` | BGTZL |
| `0x18` | DADDI | `0x19` | DADDIU |
| `0x1A` | LDL | `0x1B` | LDR |
| `0x20` | LB | `0x21` | LH |
| `0x22` | LWL | `0x23` | LW |
| `0x24` | LBU | `0x25` | LHU |
| `0x26` | LWR | `0x27` | LWU |
| `0x28` | SB | `0x29` | SH |
| `0x2A` | SWL | `0x2B` | SW |
| `0x2C` | SDL | `0x2D` | SDR |
| `0x2E` | SWR | `0x2F` | CACHE, retires, no effect |
| `0x30` | LL | `0x34` | LLD |
| `0x37` | LD | `0x38` | SC |
| `0x3C` | SCD | `0x3F` | SD |

Opcodes `0x10`, `0x11`, and `0x12` are coprocessors and stop.
LWC1, SWC1, LDC1, and SDC1 stop.

## Delay slot

The slot retires before the target is fetched. A likely branch that is
not taken discards the slot: it consumes one instruction of budget and
does not execute. A branch or jump fetched as a slot stops the run.

## Link

`LL` and `LLD` store the physical address. `SC` and `SCD` write 1 and
perform the store only when the link is that address. They write 0 and
do not store otherwise. Any other store clears the link. A stopped
instruction clears the link.

## Division by zero

| Instruction | Dividend | LO | HI |
|-------------|----------|----|----|
| DIV | negative | 1 | dividend |
| DIV | not negative | all ones, 32-bit result sign-extended | dividend |
| DIVU | any | all ones, 32-bit result sign-extended | dividend |
| DDIV | negative | 1 | dividend |
| DDIV | not negative | all ones | dividend |
| DDIVU | any | all ones | dividend |

32-bit results are sign-extended into the 64-bit HI and LO, including
the unsigned forms, matching the manual's rule for the 32-bit divide
instructions.

## Overflow

ADD, ADDI, SUB, DADD, DADDI, and DSUB stop on signed overflow and leave
the destination unchanged. The unsigned forms wrap.

## Fixture

The exit program lives at virtual `0x80001000` and uses only kseg0. It
includes a taken branch with a slot write, an untaken likely branch
whose slot is an unaligned load, a multiply, a divide, a 64-bit load
and store, and a failed link store. The pin is the 32 registers, HI,
LO, and the word at physical `0x1000` after the program's instruction
count. The bytes and the expected words are written in the test during
implementation, next to the assembly they correspond to.
