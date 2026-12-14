"use client";

import { Camera, ImageIcon } from "lucide-react";
import { useRef } from "react";

const MAX_BYTES = 15 * 1024 * 1024;

/**
 * Dois botões: "Galeria" e "Câmera". O celular só pede permissão quando a pessoa toca.
 * Se a permissão for negada, o sistema simplesmente não devolve arquivo e nada quebra.
 */
export function ImagePicker({ onPick, onError, cameraFacing = "user" }: { onPick: (url: string) => void; onError: (msg: string) => void; cameraFacing?: "user" | "environment" }) {
  const gallery = useRef<HTMLInputElement>(null);
  const camera = useRef<HTMLInputElement>(null);

  function handle(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    if (!file.type.startsWith("image/")) return onError("Escolha um arquivo de imagem.");
    if (file.size > MAX_BYTES) return onError("Imagem grande demais (máximo 15 MB).");
    onPick(URL.createObjectURL(file));
  }

  const btn = "flex flex-1 items-center justify-center gap-2 rounded-full border border-line bg-bg-2 px-4 py-2.5 text-sm font-medium hover:border-pink/50";
  return (
    <div className="flex gap-2">
      <button type="button" className={btn} onClick={() => gallery.current?.click()}>
        <ImageIcon className="size-4" /> Galeria
      </button>
      <button type="button" className={btn} onClick={() => camera.current?.click()}>
        <Camera className="size-4" /> Câmera
      </button>
      <input ref={gallery} type="file" accept="image/*" className="hidden" onChange={handle} />
      <input ref={camera} type="file" accept="image/*" capture={cameraFacing} className="hidden" onChange={handle} />
    </div>
  );
}
