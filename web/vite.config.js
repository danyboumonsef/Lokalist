import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react()],
  server: {
    port: 3000,
    // The API only allows http://localhost:3000 (CORS). If the port is taken, fail instead of
    // quietly moving to 3001, where every API call would be blocked.
    strictPort: true,
  },
});
