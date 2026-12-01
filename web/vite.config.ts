import tailwindcss from "@tailwindcss/vite";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";

const path = (relative: string) => fileURLToPath(new URL(relative, import.meta.url));

export default defineConfig({
  root: path("./"),
  plugins: [tailwindcss()],
  resolve: { alias: { "@": path("./src/") } },
  build: { outDir: path("../dist/"), emptyOutDir: true },
});
