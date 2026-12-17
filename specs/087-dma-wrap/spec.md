# Feature Specification: DMA wrap

**Feature Branch**: `087-dma-wrap`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 087. A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - DMA wrap (Priority: P1)

A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A 16-byte DMA from address 0xFF8 wraps. The first stored byte is 1 and the wrapped byte is 9.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
