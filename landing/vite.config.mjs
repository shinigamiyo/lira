import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { repository as repo, tag, asset } from "../packaging/release.json";

const links = {
  repo,
  version: tag.slice(1),
  release: repo + "/releases/tag/" + tag,
  download: repo + "/releases/download/" + tag + "/" + asset,
};

export default defineConfig({
  define: { __LIRA_RELEASE__: JSON.stringify(links) },
  build: { outDir: "dist/client" },
  plugins: [
    react(),
    {
      name: "lira-download",
      transformIndexHtml(html) {
        return html.replace("{{download}}", links.download);
      },
    },
  ],
});
