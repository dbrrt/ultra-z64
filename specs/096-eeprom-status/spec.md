# Feature Specification: EEPROM status

**Feature Branch**: `096-eeprom-status`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Wave 096. A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - EEPROM status (Priority: P1)

A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** a status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A status block that starts with FF answers 80 00 00, and a blank EEPROM read returns FF.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
