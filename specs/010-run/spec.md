# Feature Specification: Run

**Feature Branch**: `010-run`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Wave 010. One call boots a cartridge and runs until a vertical blank or the instruction budget. ultra64 run writes a PPM. The same bytes and the same sample present the same pixels. The in-repository program draws a pinned rectangle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Run one blank and see the rectangle (Priority: P1)

A caller boots the in-repository program, gives it a budget, and asks
for one vertical blank. The program fills a rectangle and waits. The
presented pixels match the saved rectangle.

**Why this priority**: This is the round's exit. The CPU, the boot, the
video interrupt, and the present path all have to agree.

**Independent Test**: Run the fixture for one blank and compare the
frame.

**Acceptance Scenarios**:

1. **Given** the fixture cartridge, a homebrew identity, and a budget of one blank, **When** the caller runs it, **Then** the presented rectangle matches the saved pixels.
2. **Given** a second run with the same bytes, the same sample, and the same budget, **When** it finishes, **Then** the pixels match the first run.

---

### User Story 2 - Stop when the budget runs out (Priority: P1)

A caller asks for a blank the program will never reach, and also sets
an instruction budget. The run returns when the budget is exhausted,
with whatever frame has been presented so far.

**Why this priority**: A missing budget would let a program spin
forever, and principle II requires a budget.

**Independent Test**: A program that never sets the video interrupt,
with a budget of 100 instructions.

**Acceptance Scenarios**:

1. **Given** no blank budget and no instruction budget, **When** the caller starts a run, **Then** the result is an error and no instruction retires.
2. **Given** an instruction budget of 100 and a program that does not present, **When** the run finishes, **Then** exactly 100 instructions have retired and the call returns.

---

### User Story 3 - Print a PPM from a file (Priority: P2)

A person points `ultra64 run` at the fixture file. The command writes a
PPM of the rectangle and exits 0. The library still does not open a
path.

**Why this priority**: The command is how a person sees the frame
without a window.

**Independent Test**: Run the command on a temporary copy of the fixture
and compare the PPM header and the first pixel.

**Acceptance Scenarios**:

1. **Given** the fixture file, **When** the person runs `ultra64 run` for one blank, **Then** the PPM matches the saved file and the status is 0.
2. **Given** a missing path, **When** the person runs the command, **Then** the status is 1 and one error line is printed.

---

### Edge Cases

- The controller sample is the one passed to that call. The fixture does not read the pad.
- The video line advances. The fixture's vertical sync is the small value in the contract, not 525.
- Count advances by one per retired instruction, as wave 004 defined.
- The wave 003 fixture still matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A run MUST boot, then retire instructions until the requested number of vertical blanks or the instruction budget, whichever comes first.
- **FR-002**: A call with neither budget MUST fail before any instruction retires.
- **FR-003**: The same image, sample, standard, memory size, and budget MUST present the same pixels.
- **FR-004**: The fixture program MUST present the rectangle in the contract after one blank.
- **FR-005**: `ultra64 run` MUST open the path, write a PPM, and exit 0 on the fixture. The library MUST NOT open a path.
- **FR-006**: The wave 003 pin MUST still match.

### Key Entities

- **Run**: A booted machine, a sample, a blank count, and an instruction budget.
- **Vertical blank**: The moment the video line wraps at the vertical sync register.
- **PPM**: The file the command writes from the presented pixels.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: One blank of the fixture presents the saved rectangle, and a second run presents the same pixels.
- **SC-002**: A call with no budget retires zero instructions.
- **SC-003**: `ultra64 run` on the fixture writes the saved PPM.
- **SC-004**: The wave 003 pin still matches.

## Assumptions

- The fixture program is integer-only and uses kseg0, so it does not need the TLB or the FPU to pass. Those waves remain in the round and their own pins still hold.
- The line cost is the Count interval in the contract. It is part of the model clock, not a measurement of the board.
- No window opens in this wave.
