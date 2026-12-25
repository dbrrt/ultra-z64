import { defineConfig } from "astro/config";

// SITE_URL is the public address. BASE_PATH is the folder the site is served from, such as /ultra-z64.
export default defineConfig({
  site: process.env.SITE_URL || undefined,
  base: process.env.BASE_PATH || "/",
  server: { port: 4321 },
  // The page uses pictures from the repository's assets folder.
  vite: { server: { fs: { allow: [".."] } } },
});
