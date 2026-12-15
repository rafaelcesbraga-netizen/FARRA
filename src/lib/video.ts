/** Vídeos curtos do álbum: limites e leitura de duração/capa no próprio celular. */

export const MAX_VIDEO_SECONDS = 15;
export const MAX_VIDEO_BYTES = 30 * 1024 * 1024;

export function isVideoFile(file: { type: string; name: string }) {
  return file.type.startsWith("video/") || /\.(mp4|mov|webm|m4v)$/i.test(file.name);
}

/** Mensagem de erro se o vídeo não pode ir pro álbum, ou null se está tudo certo. */
export function videoProblem(durationS: number, bytes: number) {
  if (!Number.isFinite(durationS) || durationS <= 0) return "Não consegui ler esse vídeo. Tente outro.";
  if (durationS > MAX_VIDEO_SECONDS + 0.5)
    return `Vídeo de ${Math.round(durationS)}s. O máximo é ${MAX_VIDEO_SECONDS} segundos: corte o vídeo no celular e tente de novo.`;
  if (bytes > MAX_VIDEO_BYTES)
    return `Vídeo muito pesado (${Math.round(bytes / 1024 / 1024)} MB, máximo 30 MB). Grave em 1080p em vez de 4K.`;
  return null;
}

export function videoExtension(file: { type: string; name: string }) {
  if (file.type === "video/quicktime" || /\.mov$/i.test(file.name)) return "mov";
  if (file.type === "video/webm" || /\.webm$/i.test(file.name)) return "webm";
  return "mp4";
}

export function videoContentType(ext: string) {
  return ext === "mov" ? "video/quicktime" : ext === "webm" ? "video/webm" : "video/mp4";
}

/** "0:12" */
export function durationClock(s: number) {
  const t = Math.round(s);
  return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`;
}

/** Lê duração, tamanho e tira uma capa (JPEG) do começo do vídeo. Roda no navegador. */
export function readVideo(file: File): Promise<{ duration: number; width: number; height: number; poster: Blob | null }> {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const v = document.createElement("video");
    v.preload = "auto";
    v.muted = true;
    v.playsInline = true;
    v.src = url;
    const done = (r: { duration: number; width: number; height: number; poster: Blob | null }) => {
      URL.revokeObjectURL(url);
      resolve(r);
    };
    const timer = setTimeout(() => {
      URL.revokeObjectURL(url);
      reject(new Error("Não consegui ler esse vídeo. Tente outro."));
    }, 20_000);
    v.onerror = () => {
      clearTimeout(timer);
      URL.revokeObjectURL(url);
      reject(new Error("Esse formato de vídeo não abre aqui. Tente gravar de novo pela câmera."));
    };
    v.onloadedmetadata = () => {
      v.currentTime = Math.min(0.5, (v.duration || 1) / 2);
    };
    v.onseeked = () => {
      clearTimeout(timer);
      const base = { duration: v.duration, width: v.videoWidth, height: v.videoHeight };
      try {
        const scale = Math.min(1, 720 / Math.max(v.videoWidth, v.videoHeight));
        const c = document.createElement("canvas");
        c.width = Math.round(v.videoWidth * scale);
        c.height = Math.round(v.videoHeight * scale);
        c.getContext("2d")!.drawImage(v, 0, 0, c.width, c.height);
        c.toBlob((b) => done({ ...base, poster: b }), "image/jpeg", 0.8);
      } catch {
        done({ ...base, poster: null });
      }
    };
  });
}
