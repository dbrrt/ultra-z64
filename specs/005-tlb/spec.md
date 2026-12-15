# Feature Specification: TLB

**Feature Branch**: `005-tlb`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 005. A 32-entry TLB. A mapped page translates. A miss enters the refill vector. A store to a clean page enters the modification handler. User mode cannot touch a kernel address. The wave 003 fixture still matches."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Translate a mapped page (Priority: P1)

A program writes one TLB entry and loads through a user-segment
address. The load hits RDRAM at the physical page the entry names.

**Why this priority**: Anything outside kseg0 needs this translation.

**Independent Test**: Map virtual page `0x00000000` to a known physical
page, store through kseg0, load through the user address.

**Acceptance Scenarios**:

1. **Given** a valid 4 KiB entry, **When** the program loads the user address, **Then** it reads the byte stored at the physical page.
2. **Given** the wave 003 fixture still running from kseg0, **When** it runs, **Then** its pin still matches.

---

### User Story 2 - Miss, invalid, and dirty (Priority: P1)

A missing page enters the TLB refill handler. A page whose valid bit is
clear enters the general handler with the invalid code, not the refill
vector. A store to a page whose dirty bit is clear enters the
modification handler and does not write.

**Why this priority**: A miss that writes anyway corrupts memory.

**Independent Test**: Three programs, one for each fault, each with a
handler that records the vector and the code.

**Acceptance Scenarios**:

1. **Given** no matching entry, **When** the load executes and the exception level is clear, **Then** control arrives at the refill vector.
2. **Given** a matching entry with the valid bit clear, **When** the load executes, **Then** control arrives at the general vector with the invalid load code.
3. **Given** a valid entry with the dirty bit clear, **When** a store executes, **Then** control arrives at the modification handler and the physical byte is unchanged.

---

### User Story 3 - Keep user mode out of kernel addresses (Priority: P2)

In user mode, a load through kseg0 is an address error. The global bit
matches an entry regardless of the address-space id. Random stays
between Wired and 31.

**Why this priority**: User code must not read kernel memory by accident.

**Independent Test**: Switch to user mode and load `0x80000000`. Probe a
global entry from another address-space id.

**Acceptance Scenarios**:

1. **Given** user mode, **When** the program loads `0x80000000`, **Then** the result is an address error and the TLB is not consulted.
2. **Given** a global entry written under one address-space id, **When** a load uses another id, **Then** the entry hits.

---

### Edge Cases

- A miss while the exception level is already set uses the general vector.
- A 64-bit address space, when that status bit is set, uses the extended refill vector on a miss.
- Page sizes are the masks in the contract. Any other mask is a reserved instruction result on the TLB write: the write stops the run.
- Wired above 31 stops the write.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The TLB MUST hold 32 entries. Indexed read, indexed write, random write, and probe MUST follow the manual.
- **FR-002**: kseg0 and kseg1 MUST remain direct maps. The user segment and kseg2/kseg3 MUST go through the TLB.
- **FR-003**: A miss with the exception level clear MUST use `0x80000000`, or the extended vector `0x80000080` when the access is a 64-bit address and the matching 64-bit status bit is set. A miss with the exception level set MUST use the general vector.
- **FR-004**: A clear valid bit MUST raise the invalid code. A store to a clear dirty bit MUST raise the modification code and MUST NOT write.
- **FR-005**: The global bit MUST ignore the address-space id. User mode MUST take an address error on a kernel virtual address.
- **FR-006**: Random MUST decrement once per retired instruction and MUST stay in the inclusive range from Wired to 31.
- **FR-007**: The wave 003 fixture MUST still match.

### Key Entities

- **Entry**: Page mask, virtual page, address-space id, global bit, and two physical sides.
- **Random**: The index a random write uses.
- **Address space**: The id in the entry-high register.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A mapped user address reads the physical byte the entry names.
- **SC-002**: A missing page, an invalid page, and a clean-page store enter three different handlers, and the clean-page store does not write.
- **SC-003**: A user-mode load of `0x80000000` is an address error.
- **SC-004**: The wave 003 pin still matches.

## Assumptions

- The fixture handlers are a few instructions in the test, not a ROM.
- xkphys, when the kernel 64-bit bit is set, is a direct physical window as the contract defines. Other 64-bit regions use the TLB.
- Cache attributes in the entry are stored and do not change the access, because the model has no cache.
