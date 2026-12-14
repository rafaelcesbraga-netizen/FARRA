import { PageHeader } from "@/components/app/PageHeader";
import type { Metadata } from "next";
import { NewGroupForm } from "./NewGroupForm";

export const metadata: Metadata = { title: "Criar grupo" };

export default function Page() {
  return (
    <>
      <PageHeader title="Criar grupo" back="/grupos" />
      <NewGroupForm />
    </>
  );
}
