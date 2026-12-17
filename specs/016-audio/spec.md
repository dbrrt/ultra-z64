# Feature Specification: Audio samples

**Feature Branch**: `016-audio`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 016. The audio interface returns 16-bit stereo samples to the caller. A length write finishes the copy before it returns. The rate is stored and reported. Time is a count of samples."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Return one buffer of samples (Priority: P1)

A caller puts 32 stereo samples in memory and names a buffer to receive
them. Writing the length copies those samples into the buffer before
the write returns. The audio interrupt bit is set. A second run of the
same bytes returns the same samples. Nothing is played.

**Why this priority**: This is the sample a later program will queue.
Until it matches, the interface is not useful.

**Independent Test**: Copy 32 stereo samples from the start of memory
into a caller buffer of the same size.

**Acceptance Scenarios**:

1. **Given** 128 bytes at the start of memory, enable set, and a caller buffer of 128 bytes, **When** the length 128 is written, **Then** the buffer matches those bytes, the remaining length is 0, and the audio interrupt bit is set.
2. **Given** a second run with the same bytes and a fresh buffer, **When** the same length is written, **Then** the buffer matches the first run.
3. **Given** that completed copy, **When** the status is read, **Then** busy and both full bits are clear, and the enabled bit is set.

---

### User Story 2 - Report the rate and acknowledge the interrupt (Priority: P1)

The caller writes a sample period and a bit period. Those values are
reported back to the caller. A read of either rate register returns the
remaining length, not the period. Writing the status clears the audio
interrupt and leaves the samples in place.

**Why this priority**: A program sets the rate before it queues
samples, and it clears the interrupt before it queues the next buffer.

**Independent Test**: Write period 1103 and bit period 15, then clear
the interrupt after the 32-sample copy.

**Acceptance Scenarios**:

1. **Given** period 1103 and bit period 15, **When** the caller asks for the stored rate, **Then** those two values are reported, and a read of either rate register returns the remaining length.
2. **Given** the audio interrupt bit set after a copy, **When** the status register is written, **Then** the interrupt bit is clear and the 128 sample bytes are unchanged.
3. **Given** a masked audio interrupt, **When** the length is consumed, **Then** the processor interrupt line is raised, and it drops when the status write clears the bit.

---

### User Story 3 - Refuse a copy that does not fit (Priority: P2)

A length written while the interface is disabled copies nothing and
does not interrupt. A length whose aligned size is zero does the same.
A copy that would read past memory, or that would not fit in the caller
buffer, writes none of its bytes and stops the run. The previous fill
picture still matches.

**Why this priority**: A partial buffer would pin the wrong samples.
The pictures already pinned must survive this wave.

**Independent Test**: Write a length with the interface disabled, and
write a length that extends past memory.

**Acceptance Scenarios**:

1. **Given** enable clear, **When** a length is written, **Then** the caller buffer is unchanged, the interrupt bit stays clear, and the run continues.
2. **Given** a length that extends past memory, or a caller buffer shorter than the copy, **When** the length is written, **Then** no sample byte changes and the run stops.
3. **Given** the previous wave's fill list, the wave 003 pin, and a load of physical `0x04900000`, **When** this wave's tests run, **Then** those results still match.

---

### Edge Cases

- One sample is a left halfword followed by a right halfword, four bytes, copied in the order they are stored. Thirty-two samples are 128 bytes. The length register is that byte count, not one less.
- The address keeps bits 23:3. The length keeps bits 17:3. The low three bits of either write are discarded, so a length of 131 copies 128 bytes and an address of 7 names address 0.
- A discarded length of zero copies nothing, does not set the interrupt, and does not stop the run.
- The sample period keeps bits 13:0. The bit period keeps bits 3:0. Neither value delays the copy. The copy does not read the wall clock, and it does not by itself advance the processor timer.
- After the write returns, busy is clear and nothing is queued, so both full bits are clear. Status bit 25 mirrors enable. Status bits 24 and 20 read as 1. The word clock, the bit clock, and the sample counter read as 0.
- A read of the address, the length, the control, the sample period, or the bit period returns the remaining length. After a finished copy that remaining length is 0.
- Writing status acknowledges the interrupt. It does not change samples, enable, or the stored periods.
- No caller buffer, or a buffer with fewer free bytes than the copy, is the same refusal as a range past memory.
- The delayed page-boundary carry, a second queued buffer, and playback through a device are outside this wave. The command does not play the samples, and the library does not open a device.
- The previous wave's fill rectangle still matches. Reading or writing the audio registers does not advance the timer.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A length write with enable set MUST copy that many aligned bytes from the stored memory address into the next free bytes of the caller buffer. The copy MUST finish before the write returns. The bytes MUST match memory. A second run of the same bytes MUST return the same samples.
- **FR-002**: Consuming a length MUST set the audio interrupt bit. Busy and both full bits MUST be clear when the write returns. A write of status MUST clear that interrupt bit and MUST leave the samples unchanged. When the audio interrupt is masked on, the processor interrupt line MUST follow that bit.
- **FR-003**: The sample period and the bit period MUST be stored and reported to the caller. A read of the address, the length, the control, or either period register MUST return the remaining length.
- **FR-004**: A disabled interface, or a length that aligns to zero, MUST copy nothing and MUST NOT set the interrupt. A copy past memory or past the caller buffer MUST write none of its bytes and MUST stop the run.
- **FR-005**: The previous fill picture MUST still match. The wave 003 pin MUST still match. Physical `0x04900000` MUST still be an error. The transfer MUST NOT read the wall clock and MUST NOT by itself advance the timer. The command MUST NOT play the samples.

### Key Entities

- **Sample buffer**: The bytes the caller provides. Finished samples occupy the front of that buffer, in the order the lengths were consumed.
- **Audio transfer**: The stored address, the remaining length, the enable bit, and the two stored periods. The remaining length is zero after a length is consumed.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 32 stereo samples, 128 bytes, match the caller buffer. The remaining length is 0. The audio interrupt bit is set. A second run matches.
- **SC-002**: Period 1103 and bit period 15 are reported to the caller. A read of either period register returns the remaining length. A status write clears the interrupt and keeps the 128 bytes.
- **SC-003**: A disabled length write changes no sample. A length past memory changes no sample and stops the run.
- **SC-004**: The previous 8 by 8 fill is still 64 red pixels. The wave 003 pin still matches. Physical `0x04900000` is still an error.

## Assumptions

- The copy is finished before the write returns, as the parallel interface finishes a copy. There is no queued second buffer and no playback clock in this wave.
- The interrupt is set at that same write. On the device the interrupt marks the start of a transfer; here the start and the consumption are the same store.
- The low three bits of the address and the length are forced clear by the register, rather than rejected.
- The caller provides the sample buffer. The library borrows it and does not allocate an audio device.
