# Feature Specification: Physical bus

**Feature Branch**: `002-bus`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 002. RDRAM of 4 or 8 MiB and a read-only cartridge window. kseg0 and kseg1 translate by masking. Every other virtual address is an error. Aligned big-endian loads and stores. Physical 0x04900000 is the pinned unknown address."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Store a word and read it back (Priority: P1)

A caller has a restored cartridge and wants memory the CPU will later
use. They write a word at the bottom of RDRAM and read it back. The
bytes land in big-endian order.

**Why this priority**: The integer core has nowhere to run until a store
survives a load.

**Independent Test**: Store `0x01020304` at physical 0 and read the word
and the four bytes.

**Acceptance Scenarios**:

1. **Given** a 4 MiB machine, **When** the caller stores `0x01020304` at physical 0, **Then** a word load returns `0x01020304` and the bytes are `01 02 03 04`.
2. **Given** the same machine, **When** the caller asks for 8 MiB, **Then** a byte store at physical `0x400000` reads back, and the 4 MiB machine rejects that address.

---

### User Story 2 - See the cartridge through the bus (Priority: P1)

A caller reads the first word of the cartridge at its physical window
and through the uncached kernel segment. A write into that window fails
and leaves the image unchanged.

**Why this priority**: Boot and DMA both start from this window.

**Independent Test**: Read physical `0x10000000` and virtual `0xB0000000` on the wave 001 fixture.

**Acceptance Scenarios**:

1. **Given** the wave 001 fixture, **When** the caller loads a word at physical `0x10000000` and at virtual `0xB0000000`, **Then** both return `0x80371240`.
2. **Given** that window, **When** the caller stores a word there, **Then** the result is an error and a following load still returns `0x80371240`.

---

### User Story 3 - Reject an address nothing maps (Priority: P1)

A caller touches an address this round does not implement. The access
fails, names that address, and writes nothing.

**Why this priority**: A silent zero would hide every device this round
has not built yet.

**Independent Test**: Load and store physical `0x04900000`.

**Acceptance Scenarios**:

1. **Given** any machine, **When** the caller loads or stores physical `0x04900000`, **Then** the result names that address and no memory changes.
2. **Given** a virtual address outside kseg0 and kseg1, **When** the caller loads it, **Then** the result is an error.

---

### Edge Cases

- A 1-byte, 2-byte, 4-byte, and 8-byte access at a natural alignment succeeds inside RDRAM.
- An access whose address is not naturally aligned for its width is an error from the bus, and it writes nothing.
- A load past the last byte of the cartridge window is an error.
- kseg0 address `0x80000000` and kseg1 address `0xA0000000` are both physical 0.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The caller MUST choose 4 MiB or 8 MiB of RDRAM. Any other size MUST be rejected before an access.
- **FR-002**: Stores and loads of 1, 2, 4, and 8 bytes MUST be big-endian and naturally aligned. An unaligned access MUST write nothing.
- **FR-003**: The cartridge window MUST begin at physical `0x10000000`, MUST be as long as the restored image, and MUST reject stores.
- **FR-004**: kseg0 (`0x80000000`–`0x9FFFFFFF`) and kseg1 (`0xA0000000`–`0xBFFFFFFF`) MUST translate by clearing the top three bits. Every other virtual address MUST be an error until a later wave maps it.
- **FR-005**: An access outside RDRAM and outside the cartridge window MUST be an error that names the physical address.
- **FR-006**: The wave 001 header of the same bytes MUST still match.

### Key Entities

- **Machine**: RDRAM of the chosen size, plus the restored cartridge image.
- **Access**: A width, a virtual or physical address, and a value.
- **Unknown address**: Physical `0x04900000`, which this roadmap does not map.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The stored word `0x01020304` reads back as that word and as the bytes `01 02 03 04`.
- **SC-002**: The 8 MiB machine accepts physical `0x400000` and the 4 MiB machine rejects it.
- **SC-003**: Both physical `0x10000000` and virtual `0xB0000000` return the fixture's first word, and a store there does not change it.
- **SC-004**: A load of physical `0x04900000` fails and names that address.

## Assumptions

- RDRAM parity bits are not modeled. A byte is eight bits.
- RCP, PIF, save, and 64DD windows are unknown addresses in this wave. Later waves map the ones they name. The pin uses `0x04900000` because no scheduled wave maps it.
- The bus call is separate from instruction execution. The CPU wave is what turns a bus error into an exception.
