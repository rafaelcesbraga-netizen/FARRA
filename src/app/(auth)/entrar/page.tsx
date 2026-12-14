import type { Metadata } from "next";
import { Suspense } from "react";
import { LoginForm } from "./LoginForm";

export const metadata: Metadata = { title: "Entrar" };

export default function Page() {
  return (
    <>
      <h1 className="mt-6 text-3xl font-bold">Bem-vindo de volta</h1>
      <p className="mt-2 text-muted">Entre para continuar a história.</p>
      <Suspense>
        <LoginForm />
      </Suspense>
    </>
  );
}
