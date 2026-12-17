# Feature Specification: Domain release

**Feature Branch**: `052-pi-rls`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 052. Domain-1 release reads 0x12. Latency stays 0x40."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Domain release (Priority: P1)

Domain-1 release reads 0x12. Latency stays 0x40.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Domain-1 release reads 0x12. Latency stays 0x40.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Domain-1 release reads 0x12. Latency stays 0x40.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Domain-1 release reads 0x12. Latency stays 0x40.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Domain-1 release reads 0x12. Latency stays 0x40.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
