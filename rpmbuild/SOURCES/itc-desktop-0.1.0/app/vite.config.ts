import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  root: "src",
  plugins: [react()],
  clearScreen: false,
  server: {
    port: 3000,
    host: "0.0.0.0",
    allowedHosts: true,
    strictPort: true,
    proxy: {
      "/api/site-search": {
        target: "https://api.inthecrack.com",
        changeOrigin: true,
        secure: true,
        headers: {
          Origin: "https://inthecrack.com",
          Referer: "https://inthecrack.com/",
        },
        rewrite: (path) => path.replace(/^\/api\/site-search/, ""),
      },
    },
    watch: {
      ignored: ["**/src-tauri/**"],
    },
  },
  build: {
    outDir: "../dist",
    emptyOutDir: true,
    target: "esnext",
  },
});
