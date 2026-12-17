# Feature Specification: Sync Load

**Feature Branch**: `050-sync-load`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 050. Sync Load retires and paints nothing of its own."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sync Load (Priority: P1)

Sync Load followed by the fill rectangle matches the fill pin. The DP bit stays clear until full sync.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: Sync Load followed by the fill rectangle matches the fill pin. The DP bit stays clear until full sync.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** Sync Load followed by the fill rectangle matches the fill pin. The DP bit stays clear until full sync.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Sync Load followed by the fill rectangle matches the fill pin. The DP bit stays clear until full sync.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sync Load followed by the fill rectangle matches the fill pin. The DP bit stays clear until full sync.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
