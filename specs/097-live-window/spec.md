# Feature Specification: Live window

**Feature Branch**: `097-live-window`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Wave 097. Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Live window (Priority: P1)

Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Each blank is shown while the run is still going, held keys are the controller, and closing the window stops the run.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used. The library test does not open a window.
