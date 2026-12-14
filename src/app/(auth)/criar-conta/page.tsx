import type { Metadata } from "next";
import { SignUpForm } from "./SignUpForm";

export const metadata: Metadata = { title: "Criar conta" };

export default function Page() {
  return (
    <>
      <h1 className="mt-6 text-3xl font-bold">Criar conta</h1>
      <p className="mt-2 text-muted">Leva um minuto. A foto você coloca depois.</p>
      <SignUpForm />
    </>
  );
}
