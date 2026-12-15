# Contract: RSP scalar

## Main-processor windows

| Physical | Access |
|----------|--------|
| `0x04000000`–`0x04000FFF` | Data memory. Widths 1, 2, 4, and 8. Naturally aligned. Big-endian. An access that does not lie entirely inside the range errors and writes nothing. |
| `0x04001000`–`0x04001FFF` | Instruction memory. Same rule. |
| `0x04040000` | `SP_DMA_SPADDR`, COP0 `c0` |
| `0x04040004` | `SP_DMA_RAMADDR`, COP0 `c1` |
| `0x04040008` | `SP_DMA_RDLEN`, COP0 `c2`. The write starts main memory → RSP. |
| `0x0404000C` | `SP_DMA_WRLEN`, COP0 `c3`. The write starts RSP → main memory. |
| `0x04040010` | `SP_STATUS`, COP0 `c4` |
| `0x04040014` | `SP_DMA_FULL`, COP0 `c5`. Reads 0. Writes are ignored. |
| `0x04040018` | `SP_DMA_BUSY`, COP0 `c6`. Reads 0. Writes are ignored. |
| `0x0404001C` | `SP_SEMAPHORE`, COP0 `c7` |
| `0x04080000` | `SP_PC`. Word access. While halted, the read is the program counter and the write sets it. While running, the access stops the run and changes nothing. |

Any other address in these windows is an error and writes nothing.
Register access is a word. `0x04900000` is still an error.

`SP_PC` bits above 11 are discarded and the low two bits are stored as
zero. The write discards a pending delay slot.

## Scalar encodings

Registers are 32 bits. Register 0 reads as zero and ignores writes.
A delay slot runs, then the program counter becomes the target. There
is no likely branch. A branch or jump in a delay slot stops the run.
The program counter after an ordinary instruction is `(pc + 4) & 0xFFC`.
The link value is `(pc + 8) & 0xFFC`.

| Opcode | Instruction | Effect |
|--------|-------------|--------|
| special `0x00`, rs = 0 | SLL | `rd = rt << sa` |
| special `0x02`, rs = 0 | SRL | Logical shift |
| special `0x03`, rs = 0 | SRA | Arithmetic shift |
| special `0x04` | SLLV | Shift by `rs` bits 4:0 |
| special `0x06` | SRLV | Logical |
| special `0x07` | SRAV | Arithmetic |
| special `0x08` | JR | Target `rs & 0xFFC` |
| special `0x09` | JALR | Link in `rd`, then the same target |
| special `0x0D` | BREAK | Halt, set broke. If interrupt-on-break, set RSP interrupt bit 0. The main processor does not stop. |
| special `0x20`, `0x21` | ADD, ADDU | 32-bit wrap |
| special `0x22`, `0x23` | SUB, SUBU | 32-bit wrap |
| special `0x24`–`0x27` | AND, OR, XOR, NOR | Bitwise |
| special `0x2A`, `0x2B` | SLT, SLTU | Signed and unsigned compare, result 0 or 1 |

SLL, SRL, and SRA with rs not zero are missing.

| Opcode | rt | Instruction |
|--------|-----|-------------|
| `0x01` | `0x00`, `0x10` | BLTZ, BLTZAL |
| `0x01` | `0x01`, `0x11` | BGEZ, BGEZAL |

BLTZAL and BGEZAL write the link even when the branch is not taken.

| Opcode | Instruction | Target when taken |
|--------|-------------|-------------------|
| `0x02` | J | `((word & 0x03FFFFFF) << 2) & 0xFFC` |
| `0x03` | JAL | Same, and link `r31` |
| `0x04` | BEQ | `(pc + 4 + sign(imm) << 2) & 0xFFC` |
| `0x05` | BNE | Same |
| `0x06` | BLEZ | `rs` signed `<= 0`. `rt` ignored |
| `0x07` | BGTZ | `rs` signed `> 0` |
| `0x08`, `0x09` | ADDI, ADDIU | `rt = rs + sign(imm)`, wrap |
| `0x0A`, `0x0B` | SLTI, SLTIU | Compare, result 0 or 1 |
| `0x0C`, `0x0D`, `0x0E` | ANDI, ORI, XORI | Immediate is zero-extended |
| `0x0F` | LUI | `rt = imm << 16`. `rs` ignored |
| `0x10`, rs = 0 | MFC0 | `rt = cop0[rd]`. `rd` above 7 stops. Semaphore still sets if `rt` is 0. |
| `0x10`, rs = 4 | MTC0 | `cop0[rd] = rt` |
| `0x20`, `0x24` | LB, LBU | Data memory, low 12 bits, sign or zero to 32 bits |
| `0x21`, `0x25` | LH, LHU | Two bytes, may be misaligned, wraps in the 4 KiB |
| `0x23` | LW | Four bytes |
| `0x28`, `0x29`, `0x2B` | SB, SH, SW | The low 1, 2, or 4 bytes of `rt` |

Every other encoding stops the run. The destination is unchanged and
the following instruction does not run. That includes COP2 (`0x12`),
LWC2 (`0x32`), and SWC2 (`0x3A`).

A not-taken branch still executes the delay slot. Its target is
`(pc + 8) & 0xFFC`.

## Transfer word

| Bits | Field |
|------|-------|
| 11:0, low three forced 0 | Row length minus 1, so the copy is `(word & 0xFF8) + 8` bytes |
| 19:12 | Row count minus 1 |
| 31:20, low three of the skip forced 0 | Bytes skipped in RDRAM between rows |

After a successful transfer both length registers read
`(skip << 20) | 0xFF8`. The address registers read the first byte after
the last byte written. Skip is not added after the last row.

## Fixture

Data words `2` and `3`. Program:

| Address | Word | Instruction |
|---------|------|-------------|
| `0x000` | `0x8C010000` | `lw r1, 0(r0)` |
| `0x004` | `0x8C020004` | `lw r2, 4(r0)` |
| `0x008` | `0x00221821` | `addu r3, r1, r2` |
| `0x00C` | `0xAC030008` | `sw r3, 8(r0)` |
| `0x010` | `0x0000000D` | `break` |

Five instructions. The word at data offset 8 is `5`. Halted and broke
are set. A second run with the same bytes stores `5` again.

## Pins that still hold

The wave 003 register pin and the wave 010 rectangle. Physical
`0x04900000` still errors.
