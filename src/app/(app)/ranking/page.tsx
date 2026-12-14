import { ComingNext } from "@/components/app/ComingNext";
import { PageHeader } from "@/components/app/PageHeader";
import { Trophy } from "lucide-react";
import type { Metadata } from "next";

export const metadata: Metadata = { title: "Ranking" };

export default function Page() {
  return (
    <>
      <PageHeader title="Ranking" />
      <ComingNext icon={<Trophy />} title="Ranking ao vivo">
        Pódio, ranking geral, mensal, semanal e por farra. Os cálculos de pontos já estão prontos e testados no banco.
      </ComingNext>
    </>
  );
}
