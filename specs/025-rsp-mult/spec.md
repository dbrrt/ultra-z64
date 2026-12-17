# Feature Specification: RSP multiply

**Feature Branch**: `025-rsp-mult`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 025. RSP multiply and divide write HI and LO. A shift whose rs field is nonzero retires as that shift."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Multiply and divide (Priority: P1)

A scalar program multiplies 7 by −3 and divides 20 by 3. The low and
high halves match the pin. A second run of the same words matches.
Division by zero completes.

**Why this priority**: A display-list program multiplies before it
stores a command. Until these encodings retire, that program stops.

**Independent Test**: Run the pinned words and read HI and LO.

**Acceptance Scenarios**:

1. **Given** the factors 7 and −3, **When** the multiply retires, **Then** LO is `0xFFFFFFEB` and HI is `0xFFFFFFFF`.
2. **Given** the dividend 20 and the divisor 3, **When** the divide retires, **Then** LO is 6 and HI is 2.
3. **Given** the same words, **When** they run again, **Then** HI and LO match the first run.
4. **Given** a divisor of zero, **When** the divide retires, **Then** the run is not stopped and HI and LO are the values in the contract.

---

### User Story 2 - A shift with rs set (Priority: P1)

SLL, SRL, and SRA retire when rs is nonzero. rs is ignored. The result
matches the same shift with rs zero. The wave 011 sum is still 5.

**Why this priority**: A program that leaves a stale value in rs stops
on a shift the scalar wave left undefined.

**Independent Test**: Shift 1 left by 4 with rs set, and with rs zero.

**Acceptance Scenarios**:

1. **Given** the value 1 and a shift of 4, **When** rs is 1, **Then** the destination is 16.
2. **Given** the same value and shift, **When** rs is 0, **Then** the destination is 16.
3. **Given** the wave 011 program, **When** it runs, **Then** the stored sum is 5.

---

### Edge Cases

- An unsigned multiply of `0x80000000` by 2 writes LO 0 and HI 1.
- A signed divide of `0x80000000` by `0xFFFFFFFF` writes LO `0x80000000` and HI 0.
- A signed divide of −1 by 0 writes LO 1 and HI `0xFFFFFFFF`.
- An unsigned divide of 5 by 0 writes LO `0xFFFFFFFF` and HI 5.
- A vector instruction is unchanged.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: MULT and MULTU MUST write the 32-by-32 product. The low half is LO and the high half is HI.
- **FR-002**: DIV and DIVU MUST write the quotient in LO and the remainder in HI. Division by zero MUST complete with the values in the contract.
- **FR-003**: SLL, SRL, and SRA MUST retire when rs is nonzero, and rs MUST be ignored.
- **FR-004**: The wave 011 sum MUST still be 5. A second run of the product MUST match.

### Key Entities

- **Product**: The 64-bit result of a 32-by-32 multiply, split into HI and LO.
- **Quotient**: LO after a divide. HI is the remainder.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 7 times −3 leaves LO `0xFFFFFFEB` and HI `0xFFFFFFFF`.
- **SC-002**: 20 divided by 3 leaves LO 6 and HI 2. Division by zero does not stop the run.
- **SC-003**: A shift of 1 by 4 is 16 whether rs is 0 or 1. The wave 011 sum is 5.

## Assumptions

- HI and LO are 32 bits. There is no 64-bit product register beyond those two halves.
- The quotient of a signed divide truncates toward zero. The remainder takes the sign of the dividend.
