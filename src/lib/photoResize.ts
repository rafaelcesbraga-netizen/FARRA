/** Tamanho final mantendo a proporção, com o lado maior limitado a `max`. */
export function fitWithin(w: number, h: number, max: number) {
  if (w <= max && h <= max) return { width: w, height: h };
  const s = max / Math.max(w, h);
  return { width: Math.round(w * s), height: Math.round(h * s) };
}

/** Reduz a foto no próprio celular antes de enviar (economiza dados e espaço). */
export async function resizePhoto(file: File, max = 2048): Promise<{ blob: Blob; width: number; height: number }> {
  const bitmap = await createImageBitmap(file, { imageOrientation: "from-image" }).catch(() => null);
  if (!bitmap) throw new Error("Não foi possível abrir essa imagem (formato não suportado?)");
  const { width, height } = fitWithin(bitmap.width, bitmap.height, max);
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Seu navegador não conseguiu processar a imagem");
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(bitmap, 0, 0, width, height);
  bitmap.close();
  const toBlob = (type: string, q: number) => new Promise<Blob | null>((r) => canvas.toBlob(r, type, q));
  const blob = (await toBlob("image/webp", 0.82)) ?? (await toBlob("image/jpeg", 0.85));
  if (!blob) throw new Error("Não foi possível gerar a imagem");
  return { blob, width, height };
}
