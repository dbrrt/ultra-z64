# Feature Specification: Window

**Feature Branch**: `018-window`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Wave 018. The macOS window shows the wave 010 rectangle. Any other system reports that it cannot open a window. The library links no window framework."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Show the rectangle (Priority: P1)

The command on macOS shows the 8 by 8 rectangle from the run wave.
The window is wide enough to hold that frame scaled toward 640 pixels,
nearest neighbor. The first pixel is red. The first pixel of the second
source row is green. The command waits until the window closes.

**Why this priority**: This is the frame a person can see. Until those
pixels match, the window is not the run wave's frame.

**Independent Test**: Scale the presented rectangle toward 640 and read
the corner pixels. Do not open a window from the test.

**Acceptance Scenarios**:

1. **Given** the 8 by 8 rectangle, **When** the window's pixels are sampled, **Then** the frame is 640 by 640, pixel `(0, 0)` is red `(255, 0, 0)`, and pixel `(0, 80)` is green `(0, 255, 0)`.
2. **Given** an empty frame, **When** a window is requested, **Then** no window is opened.
3. **Given** the library tests, **When** they run, **Then** they do not open a window.

---

### User Story 2 - Refuse a window off macOS (Priority: P1)

On any system other than macOS the command prints one line,
`ultra64: cannot open a window`, and does not present a window. The
library still links no window framework.

**Why this priority**: The product allows AppKit on the command only,
and only on macOS.

**Independent Test**: Ask to open a window on a non-macOS build.

**Acceptance Scenarios**:

1. **Given** a non-macOS command, **When** a window is requested, **Then** the command exits with `ultra64: cannot open a window` and links no AppKit.
2. **Given** the library, **When** it is built, **Then** it does not import the window and does not link AppKit.

---

### Edge Cases

- The scale is `640 / width`, and at least 1. An 8-pixel frame uses 80. Each source pixel fills that many window pixels.
- A width or height of 0 is an empty frame and opens nothing.
- The command may still write a PPM when `--out` is set. The window is additional.
- The library tests call the sampler and the empty check. They do not call the macOS presenter.
- No second window system is added.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The window MUST show the wave 010 rectangle, scaled nearest-neighbor toward 640 pixels wide. Pixel `(0, 0)` is red and pixel `(0, 80)` is green.
- **FR-002**: An empty frame MUST open no window. On a non-macOS system the command MUST report `ultra64: cannot open a window` and MUST NOT link AppKit.
- **FR-003**: The library MUST NOT link a window framework. The library tests MUST NOT open a window. The wave 010 rectangle and the earlier pins MUST still match.

### Key Entities

- **Shown frame**: The presented pixels scaled toward 640. The sampler and the window use the same scale.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The shown rectangle is 640 by 640. Its first pixel is red `(255, 0, 0)`. The pixel at `(0, 80)` is green `(0, 255, 0)`.
- **SC-002**: An empty request opens nothing. A non-macOS command prints `ultra64: cannot open a window`.
- **SC-003**: `zig build test` passes and does not open a window.

## Assumptions

- The macOS presenter already exists. This wave pins the pixels it shows.
- The test host may be macOS. The non-macOS refusal is the branch the command takes when the system is not macOS, and the test runs that branch on such a host.
