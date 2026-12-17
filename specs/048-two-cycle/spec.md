# Feature Specification: Two-cycle blend

**Feature Branch**: `048-two-cycle`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 048. One two-cycle rectangle uses the half blend."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Two-cycle blend (Priority: P1)

Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Two-cycle mode with the half-blend bit presents the wave 023 triple, 123, 123, 0. Two-cycle mode without that bit writes nothing and does not stop.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
