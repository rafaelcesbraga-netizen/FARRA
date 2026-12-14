import { SUPABASE_URL } from "@/lib/env";

/** URL pública de uma imagem do bucket de perfis (caminho aleatório, só logados conhecem). */
export function publicImageUrl(bucket: "avatars" | "group-media", path: string | null | undefined) {
  if (!path) return null;
  return `${SUPABASE_URL}/storage/v1/object/public/${bucket}/${path}`;
}

export type PixelCrop = { x: number; y: number; width: number; height: number };

function loadImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error("Não foi possível abrir a imagem"));
    img.src = src;
  });
}

/** Recorta a área escolhida e devolve um arquivo WebP leve. */
export async function cropToBlob(src: string, crop: PixelCrop, outWidth: number, outHeight: number): Promise<Blob> {
  const img = await loadImage(src);
  const canvas = document.createElement("canvas");
  canvas.width = outWidth;
  canvas.height = outHeight;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Seu navegador não conseguiu processar a imagem");
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(img, crop.x, crop.y, crop.width, crop.height, 0, 0, outWidth, outHeight);
  const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, "image/webp", 0.85));
  if (blob) return blob;
  const jpeg = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.88));
  if (!jpeg) throw new Error("Não foi possível gerar a imagem");
  return jpeg;
}

export const APP_BACKGROUNDS: Record<string, { label: string; css: string }> = {
  default: { label: "Preto", css: "#080808" },
  rosa: { label: "Brilho rosa", css: "radial-gradient(120% 60% at 50% -10%, rgba(255,126,182,0.18), transparent 60%), #080808" },
  aurora: { label: "Aurora", css: "radial-gradient(90% 50% at 0% 0%, rgba(255,182,213,0.14), transparent 60%), radial-gradient(80% 50% at 100% 10%, rgba(98,230,161,0.08), transparent 60%), #080808" },
  noite: { label: "Meia-noite", css: "linear-gradient(180deg, #0d0a14 0%, #080808 60%)" },
};

export const ACCENT_COLORS = ["#FFB6D5", "#FF7EB6", "#C9B6FF", "#9BD8FF", "#62E6A1", "#FFD27E"];
