import { PageHeader } from "@/components/app/PageHeader";
import { getMe } from "@/lib/data";
import type { Metadata } from "next";
import { EditProfileForm } from "./EditProfileForm";

export const metadata: Metadata = { title: "Editar perfil" };

export default async function Page() {
  const { profile } = await getMe();
  return (
    <>
      <PageHeader title="Editar perfil" back="/perfil" />
      <EditProfileForm profile={profile} />
    </>
  );
}
