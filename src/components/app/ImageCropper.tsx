"use client";

import { Button } from "@/components/ui/Button";
import { cropToBlob, type PixelCrop } from "@/lib/images";
import { useCallback, useState } from "react";
import Cropper from "react-easy-crop";

/** Tela cheia para recortar e reposicionar uma imagem (arrastar e pinçar para zoom). */
export function ImageCropper({
  src,
  aspect,
  round,
  outWidth,
  outHeight,
  onCancel,
  onDone,
}: {
  src: string;
  aspect: number;
  round?: boolean;
  outWidth: number;
  outHeight: number;
  onCancel: () => void;
  onDone: (blob: Blob) => Promise<void> | void;
}) {
  const [crop, setCrop] = useState({ x: 0, y: 0 });
  const [zoom, setZoom] = useState(1);
  const [area, setArea] = useState<PixelCrop | null>(null);
  const [busy, setBusy] = useState(false);
  const onComplete = useCallback((_: unknown, px: PixelCrop) => setArea(px), []);

  return (
    <div className="fixed inset-0 z-50 flex flex-col bg-black" role="dialog" aria-modal aria-label="Recortar imagem">
      <div className="relative flex-1">
        <Cropper
          image={src}
          crop={crop}
          zoom={zoom}
          aspect={aspect}
          cropShape={round ? "round" : "rect"}
          showGrid={false}
          onCropChange={setCrop}
          onZoomChange={setZoom}
          onCropComplete={onComplete}
        />
      </div>
      <div className="glass flex flex-col gap-4 px-6 pb-8 pt-4 safe-bottom">
        <input
          type="range"
          min={1}
          max={3}
          step={0.01}
          value={zoom}
          onChange={(e) => setZoom(Number(e.target.value))}
          aria-label="Zoom"
          className="w-full accent-[#FFB6D5]"
        />
        <div className="grid grid-cols-2 gap-3">
          <Button variant="secondary" onClick={onCancel} disabled={busy}>
            Cancelar
          </Button>
          <Button
            loading={busy}
            disabled={!area}
            onClick={async () => {
              if (!area) return;
              setBusy(true);
              try {
                await onDone(await cropToBlob(src, area, outWidth, outHeight));
              } finally {
                setBusy(false);
              }
            }}
          >
            Usar
          </Button>
        </div>
      </div>
    </div>
  );
}
