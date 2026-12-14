import { ChevronLeft } from "lucide-react";
import Link from "next/link";
import type { ReactNode } from "react";

export function PageHeader({ title, back, right }: { title: string; back?: string; right?: ReactNode }) {
  return (
    <header className="sticky top-0 z-30 flex h-16 items-center gap-2 bg-bg/80 px-4 backdrop-blur-lg">
      {back ? (
        <Link href={back} aria-label="Voltar" className="-ml-2 flex size-10 items-center justify-center rounded-full text-muted hover:text-text">
          <ChevronLeft />
        </Link>
      ) : null}
      <h1 className="flex-1 truncate text-xl font-bold">{title}</h1>
      {right}
    </header>
  );
}
