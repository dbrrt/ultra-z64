# Feature Specification: DMA gap

**Feature Branch**: `086-dma-gap`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 086. A skipped DMA row leaves the eight gap bytes at 0x5E."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - DMA gap (Priority: P1)

A skipped DMA row leaves the eight gap bytes at 0x5E.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A skipped DMA row leaves the eight gap bytes at 0x5E.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A skipped DMA row leaves the eight gap bytes at 0x5E.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A skipped DMA row leaves the eight gap bytes at 0x5E.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A skipped DMA row leaves the eight gap bytes at 0x5E.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
