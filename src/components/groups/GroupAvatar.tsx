import { publicImageUrl } from "@/lib/images";
import { Users } from "lucide-react";

export function GroupAvatar({ path, name, size = 52 }: { path: string | null; name: string; size?: number }) {
  const url = publicImageUrl("group-media", path);
  return (
    <span className="inline-flex shrink-0 items-center justify-center overflow-hidden rounded-2xl bg-card text-pink" style={{ width: size, height: size }}>
      {url ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={url} alt={name} className="size-full object-cover" loading="lazy" />
      ) : (
        <Users style={{ width: size * 0.42, height: size * 0.42 }} />
      )}
    </span>
  );
}
