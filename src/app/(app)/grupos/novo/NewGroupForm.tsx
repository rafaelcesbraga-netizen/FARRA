"use client";

import { CropPicker } from "@/components/app/CropPicker";
import { GroupFields, type GroupFormValues } from "@/components/groups/GroupFields";
import { Button } from "@/components/ui/Button";
import { FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { uploadGroupImage } from "@/lib/groupImages";
import { createClient } from "@/lib/supabase/client";
import { fieldErrors, groupSchema } from "@/lib/validation";
import { Users } from "lucide-react";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";

export function NewGroupForm() {
  const router = useRouter();
  const [values, setValues] = useState<GroupFormValues>({ name: "", description: "", rulesText: "" });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const [avatar, setAvatar] = useState<{ blob: Blob; url: string } | null>(null);
  const [cover, setCover] = useState<{ blob: Blob; url: string } | null>(null);

  useEffect(() => () => {
    if (avatar) URL.revokeObjectURL(avatar.url);
  }, [avatar]);
  useEffect(() => () => {
    if (cover) URL.revokeObjectURL(cover.url);
  }, [cover]);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    const parsed = groupSchema.safeParse(values);
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    setLoading(true);
    const supabase = createClient();
    const id = crypto.randomUUID();
    const { error } = await supabase.from("groups").insert({
      id,
      name: parsed.data.name,
      description: parsed.data.description || null,
      rules_text: parsed.data.rulesText || null,
    });
    if (error) {
      setLoading(false);
      return setError(friendlyError(error));
    }
    try {
      if (avatar) await uploadGroupImage(supabase, id, "avatar", avatar.blob, null);
      if (cover) await uploadGroupImage(supabase, id, "cover", cover.blob, null);
    } catch {
      // o grupo foi criado; a imagem pode ser trocada depois em "Editar grupo"
    }
    router.replace(`/grupos/${id}?novo=1`);
    router.refresh();
  }

  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-5 px-4 pb-10" noValidate>
      {error ? <FormMessage>{error}</FormMessage> : null}
      <section className="overflow-hidden rounded-[var(--radius-card)] bg-card">
        <div className="relative h-28 bg-bg-2">
          {cover ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={cover.url} alt="" className="size-full object-cover" />
          ) : (
            <div className="size-full bg-gradient-to-br from-pink/25 to-transparent" />
          )}
        </div>
        <div className="flex flex-col gap-3 p-4">
          <p className="text-sm text-muted">Capa</p>
          <CropPicker kind="cover" onBlob={(blob) => setCover({ blob, url: URL.createObjectURL(blob) })} onError={setError} />
          <div className="mt-2 flex items-center gap-4">
            <span className="flex size-16 shrink-0 items-center justify-center overflow-hidden rounded-full bg-bg-2 text-pink">
              {avatar ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={avatar.url} alt="" className="size-full object-cover" />
              ) : (
                <Users />
              )}
            </span>
            <div className="flex-1">
              <p className="mb-2 text-sm text-muted">Foto do grupo</p>
              <CropPicker kind="square" onBlob={(blob) => setAvatar({ blob, url: URL.createObjectURL(blob) })} onError={setError} />
            </div>
          </div>
        </div>
      </section>
      <GroupFields values={values} onChange={setValues} errors={errors} />
      <p className="text-sm text-muted">
        O grupo é privado: só entra quem receber convite. Pontuação padrão com multiplicador 10x. Você vira o dono e pode nomear outros admins.
      </p>
      <Button type="submit" loading={loading}>
        Criar grupo
      </Button>
    </form>
  );
}
