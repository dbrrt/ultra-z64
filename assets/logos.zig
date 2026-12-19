//! Lockup shown in the About window. The silver wordmark reads on light and dark.
//! The square icon is that wordmark on black, for the Dock and the About icon well.
pub const light: []const u8 = @embedFile("logo.png");
pub const dark: []const u8 = @embedFile("logo.png");
pub const icon: []const u8 = @embedFile("icon.png");
