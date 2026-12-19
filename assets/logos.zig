//! Lockup shown in the About window. The light file has a dark wordmark.
//! The dark file has a white wordmark, for a dark window.
//! The square icon is the Z mark, for the Dock and the About icon well.
pub const light: []const u8 = @embedFile("logo.png");
pub const dark: []const u8 = @embedFile("logo-dark.png");
pub const icon: []const u8 = @embedFile("icon.png");
