import Link from "next/link";
import type { ComponentProps, ReactNode } from "react";

type Variant = "primary" | "secondary" | "ghost" | "danger";

const base =
  "inline-flex items-center justify-center gap-2 rounded-full px-6 h-13 min-h-[52px] font-semibold transition active:scale-[0.97] disabled:opacity-50 disabled:pointer-events-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-pink";
const variants: Record<Variant, string> = {
  primary: "bg-pink text-bg hover:bg-pink-strong shadow-[0_8px_30px_-10px_rgba(255,126,182,0.6)]",
  secondary: "bg-card text-text border border-line hover:border-pink/50",
  ghost: "text-muted hover:text-text",
  danger: "bg-minus/10 text-minus border border-minus/30 hover:bg-minus/20",
};

export function Button({
  variant = "primary",
  className = "",
  loading,
  children,
  ...props
}: ComponentProps<"button"> & { variant?: Variant; loading?: boolean }) {
  return (
    <button className={`${base} ${variants[variant]} ${className}`} disabled={loading || props.disabled} {...props}>
      {loading ? <Spinner /> : null}
      {children}
    </button>
  );
}

export function ButtonLink({
  variant = "primary",
  className = "",
  href,
  children,
}: {
  variant?: Variant;
  className?: string;
  href: string;
  children: ReactNode;
}) {
  // links externos (Maps) e de telefone não passam pelo roteador do app
  if (/^(https?:|tel:)/.test(href)) {
    const external = href.startsWith("http");
    return (
      <a href={href} className={`${base} ${variants[variant]} ${className}`} {...(external ? { target: "_blank", rel: "noopener noreferrer" } : {})}>
        {children}
      </a>
    );
  }
  return (
    <Link href={href} className={`${base} ${variants[variant]} ${className}`}>
      {children}
    </Link>
  );
}

export function Spinner({ className = "" }: { className?: string }) {
  return (
    <span
      className={`inline-block size-4 animate-spin rounded-full border-2 border-current border-t-transparent ${className}`}
      aria-hidden
    />
  );
}
