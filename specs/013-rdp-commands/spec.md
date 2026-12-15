# Feature Specification: RDP Commands

**Feature Branch**: `013-rdp-commands`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 013. RDP commands as a trace. No pixels."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read a command list into a trace (Priority: P1)

A caller writes a short command list into memory and points the display
processor at it. The trace contains the fill color, the rectangle, and
the full sync, in that order. A second run of the same bytes produces
the same trace. No byte of the framebuffer changes.

**Why this priority**: This is the wave's exit. The command list has to
be readable before any later wave paints from it.

**Independent Test**: Run the fixture list and compare the three
commands, then compare a second run and one framebuffer byte.

**Acceptance Scenarios**:

1. **Given** the fixture list, **When** the caller writes the end address, **Then** the trace is the fill color, the rectangle, and the full sync, and the current address equals the end.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the trace matches the first run.
3. **Given** a sentinel byte outside the list, **When** the list is read, **Then** that byte is unchanged.

---

### User Story 2 - Reject a list that cannot be read (Priority: P1)

A list that stops in the middle of a command records nothing from that
transfer. A list aimed outside the source memory records nothing. The
run stops.

**Why this priority**: A partial command must not become a later
rectangle or triangle.

**Independent Test**: One triangle with only its first word present,
and one end address past the end of main memory.

**Acceptance Scenarios**:

1. **Given** a command that needs more words than the list holds, **When** the end address is written, **Then** the trace gains nothing from that transfer and the run stops.
2. **Given** a start address outside main memory, **When** the end address is written, **Then** the trace is unchanged and the run stops.

---

### User Story 3 - Reach the same registers from both processors (Priority: P2)

The main processor and the scalar processor see the same start, end,
and status registers. A list placed in data memory is read when the
source select says so. A full sync raises the display interrupt, and a
mode write clears it. While the transfer is frozen, an end write stores
the address and does not read commands.

**Why this priority**: Games hand lists over from either processor, and
they wait on the full-sync interrupt.

**Independent Test**: One list read from data memory, one interrupt
raised and then cleared, and one frozen end write.

**Acceptance Scenarios**:

1. **Given** the source select set and a one-command list in data memory, **When** the end address is written, **Then** the trace contains that command.
2. **Given** a full sync in the list, **When** the list is read, **Then** the display interrupt bit is set. **When** the mode register's clear bit is written, **Then** that bit is clear.
3. **Given** the freeze flag set, **When** the end address is written, **Then** the trace is unchanged. **When** freeze is cleared, **Then** the list is read.

---

### Edge Cases

- A start address equal to the end address reads no commands and is not an error.
- The low three bits of a start or end address are ignored.
- A command opcode names one of the commands in the contract, including the no-operation opcodes. The trace keeps every word of that command.
- A triangle's extra words are part of the trace. They do not change a pixel.
- The activity counters read zero. This wave has no display-processor cycle clock.
- The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum still match. Physical `0x04900000` still errors.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The registers in the contract MUST be readable and writable at the addresses the contract lists, including the repeated copies of the command-port block. Any other address in the span-test window, and any address no earlier wave maps, MUST be an error that names the address and writes nothing. Physical `0x04900000` MUST still be that error.
- **FR-002**: Writing the end address MUST read every command from the current address to the end, or from the pending start when a start write is still pending. The read MUST finish before the write returns. On success the current address MUST equal the end, and the trace MUST gain those commands in order.
- **FR-003**: The source select MUST choose main memory or data memory. An address that does not lie in the selected memory, or a list that ends before a command's last word, MUST add nothing from that transfer and MUST stop the run.
- **FR-004**: The trace MUST record the opcode and every word of each command the contract names. A fill rectangle, a texture rectangle, and a triangle MUST NOT write a pixel.
- **FR-005**: A full sync MUST set the display interrupt bit. Bit 11 of a mode write MUST clear it. The pipe flag MUST be set by a command list and clear when a full sync is recorded, and it MUST read clear after the fixture.
- **FR-006**: While freeze is set, an end write MUST store the address and MUST NOT read commands. Clearing freeze MUST then read the stored range. While flush is set, an end write MUST discard the range and MUST NOT read commands.
- **FR-007**: The scalar processor's control registers for this port MUST be the same registers the main processor uses. The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum MUST still match.

### Key Entities

- **Command port**: The start, end, and current addresses, the source select, and the freeze and flush flags.
- **Trace**: The commands read from one or more lists, in order. Each entry is an opcode and the words that belong to it.
- **Full sync**: The command that raises the display interrupt and clears the pipe flag.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The fixture trace is the fill color, the rectangle, and the full sync, a second run matches it, and the sentinel framebuffer byte is unchanged.
- **SC-002**: A short command and an out-of-range list add nothing to the trace and stop the run.
- **SC-003**: A list in data memory is traced, the display interrupt follows the full sync and the mode clear, and a frozen end write waits until freeze is cleared.
- **SC-004**: The wave 003 pin, the wave 010 rectangle, and the wave 012 vector sum still match.

## Assumptions

- A transfer finishes inside the end write, as the other copies in this player do. A second transfer is never waiting, so the pending-end flag stays clear. This is the model. It is not a measurement of the display processor's queue.
- The activity counters stay zero. The interface page defines them as cycle counts, and this wave has no cycle clock.
- The span-test registers store the written words and do not run a test. The interface page marks those bits as unverified, and this wave draws nothing.
- Commands after a full sync in the same list are still recorded. The hang that the commands page describes is not reproduced.
- Triangles are recorded at the length the commands page gives. Painting them belongs to a later wave.
- Cold boot leaves the trace empty and the port idle.
