import { ComingNext } from "@/components/app/ComingNext";
import { PageHeader } from "@/components/app/PageHeader";
import { PartyPopper } from "lucide-react";
import type { Metadata } from "next";

export const metadata: Metadata = { title: "Começar a noite" };

export default function Page() {
  return (
    <>
      <PageHeader title="Começar a noite" />
      <ComingNext icon={<PartyPopper />} title="Criar uma farra">
        Aqui você vai escolher o grupo, os participantes e começar a registrar a noite. Chega logo depois dos grupos.
      </ComingNext>
    </>
  );
}
