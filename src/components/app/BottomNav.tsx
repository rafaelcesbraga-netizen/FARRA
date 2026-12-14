"use client";

import { House, Plus, Trophy, User, Users } from "lucide-react";
import Link from "next/link";
import { usePathname } from "next/navigation";

const items = [
  { href: "/inicio", label: "Início", Icon: House },
  { href: "/grupos", label: "Grupos", Icon: Users },
  { href: "/nova-farra", label: "Começar a noite", Icon: Plus, center: true },
  { href: "/ranking", label: "Ranking", Icon: Trophy },
  { href: "/perfil", label: "Perfil", Icon: User },
];

export function BottomNav() {
  const path = usePathname();
  return (
    <nav className="glass fixed inset-x-0 bottom-0 z-40 border-t border-white/5 safe-bottom" aria-label="Navegação principal">
      <ul className="mx-auto flex max-w-md items-end justify-around px-2 pt-2">
        {items.map(({ href, label, Icon, center }) => {
          const active = path === href || path.startsWith(href + "/");
          if (center) {
            return (
              <li key={href} className="-mt-7">
                <Link
                  href={href}
                  aria-label={label}
                  className="flex size-16 items-center justify-center rounded-full bg-pink text-bg shadow-[0_10px_30px_-6px_rgba(255,126,182,0.7)] transition duration-200 hover:bg-pink-strong active:scale-90"
                >
                  <Icon className="size-8" strokeWidth={2.4} />
                </Link>
              </li>
            );
          }
          return (
            <li key={href}>
              <Link
                href={href}
                aria-current={active ? "page" : undefined}
                className={`flex w-16 flex-col items-center gap-1 py-1 text-[11px] font-medium transition ${active ? "text-pink" : "text-muted hover:text-text"}`}
              >
                <Icon className="size-6" strokeWidth={active ? 2.4 : 1.8} />
                {label}
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
