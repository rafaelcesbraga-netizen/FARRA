"use client";

import { ImageCropper } from "@/components/app/ImageCropper";
import { ImagePicker } from "@/components/app/ImagePicker";
import { useState } from "react";

/** Escolher (galeria/câmera) + recortar. Devolve o arquivo pronto para envio. */
export function CropPicker({
  kind,
  onBlob,
  onError,
}: {
  kind: "square" | "cover";
  onBlob: (blob: Blob) => Promise<void> | void;
  onError: (msg: string) => void;
}) {
  const [src, setSrc] = useState<string | null>(null);
  const square = kind === "square";
  return (
    <>
      <ImagePicker cameraFacing={square ? "user" : "environment"} onPick={setSrc} onError={onError} />
      {src ? (
        <ImageCropper
          src={src}
          aspect={square ? 1 : 3}
          round={square}
          outWidth={square ? 512 : 1500}
          outHeight={square ? 512 : 500}
          onCancel={() => {
            URL.revokeObjectURL(src);
            setSrc(null);
          }}
          onDone={async (blob) => {
            try {
              await onBlob(blob);
            } finally {
              URL.revokeObjectURL(src);
              setSrc(null);
            }
          }}
        />
      ) : null}
    </>
  );
}
