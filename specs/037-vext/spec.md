# Feature Specification: Vector pack

**Feature Branch**: `037-vext`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 037. Six vector opcodes pack one eight-lane result."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Vector pack (Priority: P1)

VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane.

**Why this priority**: This is the wave's exit. An earlier pin that this wave does not name still matches.

**Independent Test**: VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane.

**Acceptance Scenarios**:

1. **Given** the fixture for this wave, **When** it runs, **Then** VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane.
2. **Given** a second run with the same bytes, **When** it finishes, **Then** the result matches the first run.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane.
- **FR-002**: A pin from an earlier wave that this wave does not name MUST still match.

### Key Entities

- **Pin**: The result named above.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: VAND, VXOR, VADD, VMOV, VEQ, and VMRG produce lanes 4, 4, 0, 8, 0, 12, 0, 16. Compute code 0x12 still stops and writes no lane.

## Assumptions

- The caller owns the bytes and the budget. The test builds the fixture. No cartridge from `roms/` is used.
