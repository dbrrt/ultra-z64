# Feature Specification: RSP Vector

**Feature Branch**: `012-rsp-vector`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 012. The RSP vector unit. Scalar memory and the scalar instruction set stay as wave 011 left them."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Add two vectors and store the sum (Priority: P1)

A caller places two eight-lane vectors in data memory, runs a short
program that loads them, adds them, and stores the sum. Each lane of
the stored sum matches, and a second run of the same bytes matches the
first.

**Why this priority**: This is the wave's exit. The vector file, a
vector load, a vector add, and a vector store have to agree.

**Independent Test**: Run the fixture for its pinned instruction count
and compare the sixteen stored bytes.

**Acceptance Scenarios**:

1. **Given** the fixture and its two source vectors, **When** the caller retires the pinned count, **Then** the stored sum matches and the processor is halted.
2. **Given** a second run with the same bytes and the same count, **When** it finishes, **Then** the stored sum matches the first run.

---

### User Story 2 - Multiply, broadcast, and move a lane (Priority: P1)

A fractional multiply of two lanes matches the pinned result, including
the case where both lanes are the most negative value. Selecting one
element of a source uses that element for every lane. Moving one
element changes only that lane of the destination.

**Why this priority**: Vector code is wrong if the product, the
element selector, or a one-lane move follows a different rule.

**Independent Test**: One fractional multiply, one broadcast add, and
one element move.

**Acceptance Scenarios**:

1. **Given** two lanes whose product is one quarter, **When** the fractional multiply retires, **Then** the destination lane is that quarter. **Given** both lanes are the most negative value, **When** it retires, **Then** the destination is the largest positive lane value.
2. **Given** a source whose lanes differ, **When** an add broadcasts one element, **Then** every destination lane used that element.
3. **Given** a move of one element, **When** it retires, **Then** only that lane of the destination changes.

---

### User Story 3 - Keep the scalar machine (Priority: P2)

The scalar sum from the previous wave still matches. A scalar encoding
that is not a vector instruction still stops the run. The main
processor's rectangle pin still matches.

**Why this priority**: This wave replaces the previous wave's stop on
vector encodings. It must not retire a scalar encoding that was already
rejected.

**Independent Test**: The previous scalar fixture, one missing scalar
opcode, and the rectangle pin.

**Acceptance Scenarios**:

1. **Given** the previous scalar fixture, **When** it runs, **Then** the sum and the two flags still match.
2. **Given** a scalar encoding the previous wave rejected and that this wave does not list, **When** it is next, **Then** the run stops and the destination is unchanged.

---

### Edge Cases

- A vector load or store uses data memory only, and the address wraps inside that 4 KiB.
- An aligned quad load reads sixteen bytes. A quad load that starts mid-line reads only the bytes through the end of that sixteen-byte line.
- The accumulator keeps the wide product. Reading it back returns the high, middle, or low slice named by the read.
- Register 0 of the scalar file still reads as zero when a vector move targets it.
- The wave 010 rectangle still matches. Physical `0x04900000` is still an error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The vector file MUST contain 32 registers of eight lanes. Each lane is a 16-bit value. At the start of a machine every lane, the accumulator, and the compare flags MUST be zero.
- **FR-002**: Every vector instruction listed in the contract MUST retire as that contract defines, including loads, stores, arithmetic, compares, and reciprocal steps. An encoding the contract does not list MUST stop the run without writing a lane.
- **FR-003**: The element selector MUST choose the source lanes named in the contract. A move of one element MUST leave the other lanes of the destination unchanged.
- **FR-004**: A vector load or store MUST use data memory, MUST wrap inside those 4 KiB, and MUST follow the width and alignment the contract names for that instruction.
- **FR-005**: The fractional multiply MUST round and saturate as the contract states. The product of the two most negative lanes MUST store the largest positive lane value.
- **FR-006**: The previous wave's scalar fixture, a missing scalar opcode, the wave 010 rectangle, and physical `0x04900000` MUST still match. Vector encodings that the previous wave stopped on, and that this contract lists, MUST retire instead.

### Key Entities

- **Vector register**: Eight lanes of 16 bits.
- **Accumulator**: Eight lanes of 48 bits. A read returns one 16-bit slice.
- **Compare flags**: The carry, compare, and extension bits each instruction in the contract reads or writes.
- **Element selector**: The field that picks which source lanes take part.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The fixture stores the pinned sixteen-byte sum, and a second run stores the same bytes.
- **SC-002**: The fractional multiply of one half by one half stores one quarter. The multiply of the two most negative lanes stores the largest positive lane value. A broadcast add uses one source element for every lane.
- **SC-003**: The previous scalar fixture still matches. A missing scalar opcode still stops with the destination unchanged. The wave 010 rectangle still matches.

## Assumptions

- One vector instruction retires in the same step as the scalar instruction that contains it. This wave does not model a separate vector pipeline.
- The reciprocal and reciprocal-square-root steps use the fixed tables named in the contract. They are not a floating-point divide.
- Loads and stores that the contract does not name still stop the run.
- The previous wave's stop on a listed vector encoding is replaced by retirement. A scalar encoding that wave rejected, and that this contract does not list, still stops.
