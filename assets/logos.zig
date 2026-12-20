//! The silver wordmark reads on light and dark.
//! The square icon is the console character, for the About window and the README.
//! The Dock icon is the same art inset on the macOS icon grid.
pub const light: []const u8 = @embedFile("logo.png");
pub const dark: []const u8 = @embedFile("logo.png");
pub const icon: []const u8 = @embedFile("icon.png");
pub const dock: []const u8 = @embedFile("icon-mac.png");
