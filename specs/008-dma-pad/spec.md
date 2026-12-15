# Feature Specification: DMA and controllers

**Feature Branch**: `008-dma-pad`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 008. PI DMA copies between the cartridge and RDRAM. Four controller ports answer a joybus read. An empty port sets the no-device bit. Misaligned DMA is an error."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Copy bytes from the cartridge (Priority: P1)

A program writes a cartridge address, an RDRAM address, and a length.
The bytes appear in RDRAM. A copy the other way is available for a
device that accepts writes. The cartridge ROM itself still rejects a
CPU store.

**Why this priority**: Software moves code and data with this copy, not
with a long uncached load loop.

**Independent Test**: Copy 32 bytes from the start of the cartridge into
RDRAM and compare them.

**Acceptance Scenarios**:

1. **Given** a 32-byte copy from the cartridge window into RDRAM, **When** the length register is written, **Then** those 32 bytes match and the finish bit is set.
2. **Given** an RDRAM address that is not 8-byte aligned, or a cartridge address that is not 2-byte aligned, **When** the length is written, **Then** the result is an error and RDRAM is unchanged.

---

### User Story 2 - Read a controller (Priority: P1)

A caller says port 1 is present and holding A, with the stick off
center. A joybus read returns the A bit and those stick bytes. Ports
2, 3, and 4, left absent, report no device.

**Why this priority**: The run wave needs one sample per call.

**Independent Test**: Process one joybus block with A held and the other
ports absent.

**Acceptance Scenarios**:

1. **Given** port 1 holding A and stick bytes 20 and -10, **When** the pad-read command runs, **Then** the response contains the A bit and those stick bytes.
2. **Given** port 2 absent, **When** its channel is processed, **Then** the no-device bit is set and no button bytes are written.
3. **Given** a pak command on port 1 with no pak, **When** it runs, **Then** the response is a device error.

---

### User Story 3 - Reach PIF RAM (Priority: P2)

The 64 bytes of PIF RAM are readable and writable. Reads of the PIF ROM
region below them return zero. A 64-byte serial copy moves that block
to or from RDRAM.

**Why this priority**: The controller protocol lives in that block.

**Independent Test**: Store a byte in PIF RAM and read it back. Read the
first byte of the PIF ROM region.

**Acceptance Scenarios**:

1. **Given** a byte stored at the first PIF RAM address, **When** it is loaded back, **Then** the byte matches.
2. **Given** a load of the PIF ROM region, **When** it completes, **Then** the byte is zero.

---

### Edge Cases

- The length written is one less than the number of bytes moved. A write of 31 moves 32 bytes.
- The domain-1 timing registers take the three configuration bytes from the restored header.
- The default sample is port 1 present, no buttons, stick centered, ports 2–4 absent.
- This wave sets a finish bit on the interface. It does not enter the CPU interrupt handler. Wave 009 delivers interrupts.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A write of the PI write-length MUST copy from the cartridge bus into RDRAM. A write of the PI read-length MUST copy from RDRAM toward the cartridge bus.
- **FR-002**: The byte count MUST be the low 24 bits of the written value plus one. The RDRAM address MUST be 8-byte aligned. The cartridge address MUST be 2-byte aligned.
- **FR-003**: PIF RAM MUST be the 64 bytes at physical `0x1FC007C0`. Reads of the PIF ROM region below that MUST return zero.
- **FR-004**: A 64-byte serial copy MUST move those bytes either way.
- **FR-005**: When the block's run byte is set, each channel MUST answer a status query and a pad read for a present controller, and MUST set the no-device bit for an absent port.
- **FR-006**: A pak command with no pak MUST return a device error. The button map MUST be the contract's map.
- **FR-007**: The wave 002 unknown-address pin MUST still fail.

### Key Entities

- **PI transfer**: DRAM address, cartridge address, length, finish bit.
- **Port**: Absent, or a 16-bit button word and two stick bytes.
- **PIF block**: 64 bytes, processed when the last byte asks.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A 32-byte cartridge copy matches the image bytes, and a misaligned copy changes nothing.
- **SC-002**: A pad read with A held returns that bit and the stick bytes, and an empty port sets the no-device bit.
- **SC-003**: PIF RAM retains a stored byte, and a PIF ROM load returns zero.
- **SC-004**: Physical `0x04900000` is still an error.

## Assumptions

- The misaligned first-block behavior of the real PI is unscheduled. This wave rejects those alignments instead of approximating them.
- Save RAM on the cartridge bus is wave 017. A read-length aimed at the ROM window does not modify the image.
- Four ports are the whole connector. No mouse, voice unit, or keyboard.
