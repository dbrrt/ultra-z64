# Feature Specification: Link retry

**Feature Branch**: `032-link-retry`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 032. An interrupt between a link load and its store fails the store. The retry writes."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fail the store, then retry (Priority: P1)

A link load records the address. Before the link store runs, an
interrupt is taken. The store writes 0 to its register and leaves
memory unchanged. The handler returns. The same load and store, with
the value loaded again, write the word.

**Why this priority**: A message send retries when an interrupt breaks
the pair. A store that succeeds anyway, or a retry that cannot write,
drops the message.

**Independent Test**: Run the pair across one timer interrupt, then the retry.

**Acceptance Scenarios**:

1. **Given** the word 7 and the value `0x11`, **When** the interrupt is taken before the store, **Then** the register is 0 and the word is still 7.
2. **Given** the handler has returned, **When** the pair runs again, **Then** the word is `0x11` and the register is 1.
3. **Given** the wave 004 timer fixture, **When** its test runs, **Then** it still matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: An interrupt MUST clear the link record before the handler runs.
- **FR-002**: The link store MUST write 0 and MUST NOT write memory when the record is clear.
- **FR-003**: The same pair, after the handler returns, MUST write the word.
- **FR-004**: The wave 004 timer fixture MUST still match.

### Key Entities

- **Link record**: The physical address from the link load.
- **Retry**: A second load and store after the handler returns.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the failed store the word is 7 and the register is 0.
- **SC-002**: After the retry the word is `0x11` and the register is 1.

## Assumptions

- The interrupt is the timer. The handler returns to the store.
