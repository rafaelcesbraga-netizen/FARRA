import type { ComponentProps, ReactNode } from "react";

export function Field({
  label,
  error,
  hint,
  className = "",
  right,
  ...props
}: ComponentProps<"input"> & { label: string; error?: string; hint?: ReactNode; right?: ReactNode }) {
  const id = props.id ?? props.name;
  return (
    <label htmlFor={id} className={`block ${className}`}>
      <span className="mb-1.5 block text-sm font-medium text-muted">{label}</span>
      <span className="relative block">
        <input
          id={id}
          aria-invalid={Boolean(error)}
          className={`h-13 min-h-[52px] w-full rounded-2xl border bg-bg-2 px-4 text-base text-text placeholder:text-neutral-600 outline-none transition focus:border-pink ${
            error ? "border-minus/70" : "border-line"
          } ${right ? "pr-12" : ""}`}
          {...props}
        />
        {right ? <span className="absolute inset-y-0 right-3 flex items-center">{right}</span> : null}
      </span>
      {error ? (
        <span className="mt-1.5 block text-sm text-minus" role="alert">
          {error}
        </span>
      ) : hint ? (
        <span className="mt-1.5 block text-xs text-muted">{hint}</span>
      ) : null}
    </label>
  );
}

export function TextArea({
  label,
  error,
  hint,
  ...props
}: ComponentProps<"textarea"> & { label: string; error?: string; hint?: ReactNode }) {
  const id = props.id ?? props.name;
  return (
    <label htmlFor={id} className="block">
      <span className="mb-1.5 block text-sm font-medium text-muted">{label}</span>
      <textarea
        id={id}
        rows={3}
        className={`w-full resize-none rounded-2xl border bg-bg-2 px-4 py-3 text-base text-text placeholder:text-neutral-600 outline-none transition focus:border-pink ${
          error ? "border-minus/70" : "border-line"
        }`}
        {...props}
      />
      {error ? <span className="mt-1.5 block text-sm text-minus">{error}</span> : hint ? <span className="mt-1.5 block text-xs text-muted">{hint}</span> : null}
    </label>
  );
}

export function FormMessage({ kind = "error", children }: { kind?: "error" | "success"; children: ReactNode }) {
  return (
    <p
      role={kind === "error" ? "alert" : "status"}
      className={`rounded-2xl border px-4 py-3 text-sm ${
        kind === "error" ? "border-minus/30 bg-minus/10 text-minus" : "border-plus/30 bg-plus/10 text-plus"
      }`}
    >
      {children}
    </p>
  );
}
