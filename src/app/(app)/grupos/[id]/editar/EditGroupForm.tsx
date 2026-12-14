"use client";

import { useConfirm } from "@/components/ui/useConfirm";
import { CropPicker } from "@/components/app/CropPicker";
import { GroupAvatar } from "@/components/groups/GroupAvatar";
import { GroupFields, type GroupFormValues } from "@/components/groups/GroupFields";
import { Button } from "@/components/ui/Button";
import { FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { uploadGroupImage } from "@/lib/groupImages";
import { publicImageUrl } from "@/lib/images";
import { createClient } from "@/lib/supabase/client";
import type { Group } from "@/lib/types";
import { fieldErrors, groupSchema } from "@/lib/validation";
import { useRouter } from "next/navigation";
import { useState } from "react";

export function EditGroupForm({ group }: { group: Group }) {
  const router = useRouter();
  const supabase = createClient();
  const [values, setValues] = useState<GroupFormValues>({ name: group.name, description: group.description ?? "", rulesText: group.rules_text ?? "" });
  const [avatarPath, setAvatarPath] = useState(group.avatar_path);
  const [coverPath, setCoverPath] = useState(group.cover_path);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [msg, setMsg] = useState<{ kind: "error" | "success"; text: string } | null>(null);
  const [saving, setSaving] = useState(false);
  const [archiving, setArchiving] = useState(false);
  const [confirm, confirmUi] = useConfirm();

  async function save(e: React.FormEvent) {
    e.preventDefault();
    const parsed = groupSchema.safeParse(values);
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    setSaving(true);
    const { error } = await supabase
      .from("groups")
      .update({ name: parsed.data.name, description: parsed.data.description || null, rules_text: parsed.data.rulesText || null })
      .eq("id", group.id);
    setSaving(false);
    if (error) return setMsg({ kind: "error", text: friendlyError(error) });
    router.push(`/grupos/${group.id}`);
    router.refresh();
  }

  async function image(target: "avatar" | "cover", blob: Blob) {
    try {
      const path = await uploadGroupImage(supabase, group.id, target, blob, target === "avatar" ? avatarPath : coverPath);
      if (target === "avatar") setAvatarPath(path);
      else setCoverPath(path);
      setMsg({ kind: "success", text: "Imagem atualizada." });
      router.refresh();
    } catch (err) {
      setMsg({ kind: "error", text: friendlyError(err) });
    }
  }

  async function toggleArchive() {
    const archive = !group.archived_at;
    if (
      archive &&
      !(await confirm({ title: "Arquivar o grupo?", text: "Ninguém poderá criar farras nem convites até você desarquivar. O histórico continua guardado.", confirmLabel: "Arquivar", danger: true }))
    )
      return;
    setArchiving(true);
    const { error } = await supabase.from("groups").update({ archived_at: archive ? new Date().toISOString() : null }).eq("id", group.id);
    setArchiving(false);
    if (error) return setMsg({ kind: "error", text: friendlyError(error) });
    router.push(`/grupos/${group.id}`);
    router.refresh();
  }

  const cover = publicImageUrl("group-media", coverPath);
  const onError = (text: string) => setMsg({ kind: "error", text });

  return (
    <form onSubmit={save} className="flex flex-col gap-5 px-4 pb-10" noValidate>
      {confirmUi}
      {msg ? <FormMessage kind={msg.kind}>{msg.text}</FormMessage> : null}
      <section className="overflow-hidden rounded-[var(--radius-card)] bg-card">
        <div className="h-28 bg-bg-2">
          {cover ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={cover} alt="" className="size-full object-cover" />
          ) : (
            <div className="size-full bg-gradient-to-br from-pink/25 to-transparent" />
          )}
        </div>
        <div className="flex flex-col gap-3 p-4">
          <p className="text-sm text-muted">Capa</p>
          <CropPicker kind="cover" onBlob={(b) => image("cover", b)} onError={onError} />
          <div className="mt-2 flex items-center gap-4">
            <GroupAvatar path={avatarPath} name={values.name} size={64} />
            <div className="flex-1">
              <p className="mb-2 text-sm text-muted">Foto do grupo</p>
              <CropPicker kind="square" onBlob={(b) => image("avatar", b)} onError={onError} />
            </div>
          </div>
        </div>
      </section>
      <GroupFields values={values} onChange={setValues} errors={errors} />
      <Button type="submit" loading={saving}>
        Salvar
      </Button>
      <Button type="button" variant={group.archived_at ? "secondary" : "danger"} loading={archiving} onClick={toggleArchive}>
        {group.archived_at ? "Desarquivar grupo" : "Arquivar grupo"}
      </Button>
    </form>
  );
}
