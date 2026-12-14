import { publicImageUrl } from "@/lib/images";

export function Avatar({
  path,
  name,
  size = 44,
  ring,
  className = "",
}: {
  path: string | null | undefined;
  name: string;
  size?: number;
  ring?: string;
  className?: string;
}) {
  const url = publicImageUrl("avatars", path);
  const initials = name
    .split(" ")
    .filter(Boolean)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase())
    .join("");
  return (
    <span
      className={`relative inline-flex shrink-0 items-center justify-center overflow-hidden rounded-full bg-card text-muted ${className}`}
      style={{ width: size, height: size, boxShadow: ring ? `0 0 0 2px #080808, 0 0 0 4px ${ring}` : undefined }}
    >
      {url ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={url} alt={name} className="size-full object-cover" loading="lazy" />
      ) : (
        <span className="font-semibold" style={{ fontSize: size * 0.36 }}>
          {initials || "?"}
        </span>
      )}
    </span>
  );
}
