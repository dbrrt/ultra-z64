# Feature Specification: DP sync

**Feature Branch**: `019-dp-sync`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 019. Full sync and pipe sync finish before the end write returns. Busy is clear. Full sync raises the DP interrupt. Fill and copy rectangles stay as they are."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Finish the sync before the write returns (Priority: P1)

A list that ends in pipe sync or full sync has finished when the end
write returns. Busy is clear. Full sync sets the DP interrupt bit.
Pipe sync does not. A command that is neither sync sets busy.

**Why this priority**: A program waits on this bit before it reuses
the color image. Until busy is clear at the return, the wait is wrong.

**Independent Test**: Write a fill-color command, then a pipe sync,
then a full sync on a fresh list.

**Acceptance Scenarios**:

1. **Given** a fill-color command, **When** the end write returns, **Then** busy is set and the DP interrupt bit is clear.
2. **Given** a pipe sync, **When** the end write returns, **Then** busy is clear and the DP interrupt bit stays clear.
3. **Given** a full sync, **When** the end write returns, **Then** busy is clear and the DP interrupt bit is set.

---

### User Story 2 - Keep the fill picture (Priority: P1)

The fill rectangle's pixels are unchanged. A list in data memory is
still accepted. The sync does not by itself advance the timer.

**Why this priority**: The pictures already pinned must survive the
busier status bit.

**Independent Test**: Present the 8 by 8 red fill after this wave's tests.

**Acceptance Scenarios**:

1. **Given** the fill list, **When** it is presented, **Then** the 64 pixels are still red `(255, 0, 0, 0)`.
2. **Given** a full sync stored in data memory, **When** the end write returns, **Then** the DP interrupt bit is set.
3. **Given** either sync, **When** the write returns, **Then** the timer is unchanged.

---

### Edge Cases

- Pipe sync is command `0x27`. Full sync is command `0x29`. Both are one word.
- Busy is status bit 5. It is clear after either sync and set after any other command in the list. The last command wins.
- Full sync sets MIPS-interface pending bit 5. Pipe sync does not clear that bit if an earlier full sync set it.
- The copy finishes inside the end write, as it does now. Count does not advance.
- A short or out-of-range list still appends nothing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Pipe sync and full sync MUST finish before the end write returns. Busy MUST be clear after either. Any other command MUST set busy.
- **FR-002**: Full sync MUST set the DP interrupt bit. Pipe sync MUST NOT set it.
- **FR-003**: The fill rectangle MUST still be 64 red pixels. A data-memory list MUST still be accepted. The sync MUST NOT advance the timer.

### Key Entities

- **Sync**: A pipe sync or a full sync at the end of a list. Busy and the DP interrupt are the result a read sees when the write returns.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After a fill-color command, busy is set. After pipe sync, busy is clear and the DP bit is clear. After full sync, busy is clear and the DP bit is set.
- **SC-002**: The 8 by 8 fill is still 64 red pixels. The timer is unchanged.

## Assumptions

- The list is still read to completion inside the end write. There is no cycle of busy time after the return.
- Status bit 5 is the busy bit this wave reports. Other activity counters stay 0.
