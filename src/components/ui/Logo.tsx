export function Logo({ className = "", size = "md" }: { className?: string; size?: "sm" | "md" | "xl" }) {
  const sizes = { sm: "text-lg", md: "text-2xl", xl: "text-6xl" };
  return (
    <span className={`font-extrabold tracking-[0.22em] text-pink ${sizes[size]} ${className}`} aria-label="FARRA">
      FARRA
    </span>
  );
}
