import { defineConfig } from "astro/config";

const base = process.env.BASE_PATH || "/";

// SITE_URL is the public address. BASE_PATH is the folder the site is served from, such as /ultra-z64.
export default defineConfig({
  site: process.env.SITE_URL || undefined,
  base,
  server: { port: 4321 },
  // The player had a page of its own before it moved to the home page.
  redirects: { "/play": base.replace(/\/?$/, "/") },
  // The page uses pictures from the repository's assets folder.
  vite: { server: { fs: { allow: [".."] } } },
});
