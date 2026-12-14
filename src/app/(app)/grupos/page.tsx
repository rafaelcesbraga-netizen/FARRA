import { ComingNext } from "@/components/app/ComingNext";
import { PageHeader } from "@/components/app/PageHeader";
import { Users } from "lucide-react";
import type { Metadata } from "next";

export const metadata: Metadata = { title: "Grupos" };

export default function Page() {
  return (
    <>
      <PageHeader title="Grupos" />
      <ComingNext icon={<Users />} title="Grupos e convites">
        Criar grupos, convidar por link, código ou QR Code e ver a página de cada grupo. O banco de dados já está pronto para isso.
      </ComingNext>
    </>
  );
}
