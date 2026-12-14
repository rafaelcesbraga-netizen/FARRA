import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "FARRA",
    short_name: "FARRA",
    description: "Toda noite tem uma história.",
    start_url: "/inicio",
    display: "standalone",
    background_color: "#080808",
    theme_color: "#080808",
    lang: "pt-BR",
    icons: [
      { src: "/icon.svg", sizes: "any", type: "image/svg+xml" },
    ],
  };
}
