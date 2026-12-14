"use client";

import { ImageCropper } from "@/components/app/ImageCropper";
import { ImagePicker } from "@/components/app/ImagePicker";
import { Avatar } from "@/components/ui/Avatar";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage, TextArea } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { ACCENT_COLORS, APP_BACKGROUNDS, publicImageUrl } from "@/lib/images";
import { createClient } from "@/lib/supabase/client";
import type { Profile } from "@/lib/types";
import { fieldErrors, profileSchema } from "@/lib/validation";
import { Check, Trash2 } from "lucide-react";
import { useRouter } from "next/navigation";
import { useState } from "react";

type Target = "avatar" | "cover";

export function EditProfileForm({ profile }: { profile: Profile }) {
  const router = useRouter();
  const supabase = createClient();
  const [form, setForm] = useState({
    firstName: profile.first_name,
    lastName: profile.last_name,
    bio: profile.bio ?? "",
    accentColor: profile.accent_color,
    appBackground: profile.app_background,
  });
  const [avatarPath, setAvatarPath] = useState(profile.avatar_path);
  const [coverPath, setCoverPath] = useState(profile.cover_path);
  const [cropping, setCropping] = useState<{ target: Target; src: string } | null>(null);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [message, setMessage] = useState<{ kind: "error" | "success"; text: string } | null>(null);
  const [saving, setSaving] = useState(false);

  async function uploadImage(target: Target, blob: Blob) {
    const ext = blob.type === "image/webp" ? "webp" : "jpg";
    const path = `${profile.id}/${target}-${crypto.randomUUID()}.${ext}`;
    const { error: upErr } = await supabase.storage.from("avatars").upload(path, blob, { contentType: blob.type, cacheControl: "31536000" });
    if (upErr) throw upErr;
    const column = target === "avatar" ? "avatar_path" : "cover_path";
    const { error } = await supabase.from("profiles").update({ [column]: path }).eq("id", profile.id);
    if (error) {
      await supabase.storage.from("avatars").remove([path]);
      throw error;
    }
    const old = target === "avatar" ? avatarPath : coverPath;
    if (old) await supabase.storage.from("avatars").remove([old]);
    if (target === "avatar") setAvatarPath(path);
    else setCoverPath(path);
  }

  async function removeImage(target: Target) {
    const old = target === "avatar" ? avatarPath : coverPath;
    if (!old) return;
    const column = target === "avatar" ? "avatar_path" : "cover_path";
    const { error } = await supabase.from("profiles").update({ [column]: null }).eq("id", profile.id);
    if (error) return setMessage({ kind: "error", text: friendlyError(error) });
    await supabase.storage.from("avatars").remove([old]);
    if (target === "avatar") setAvatarPath(null);
    else setCoverPath(null);
    router.refresh();
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setMessage(null);
    const parsed = profileSchema.safeParse(form);
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    setSaving(true);
    const d = parsed.data;
    const { error } = await supabase
      .from("profiles")
      .update({ first_name: d.firstName, last_name: d.lastName, bio: d.bio || null, accent_color: d.accentColor, app_background: d.appBackground })
      .eq("id", profile.id);
    setSaving(false);
    if (error) return setMessage({ kind: "error", text: friendlyError(error) });
    setMessage({ kind: "success", text: "Perfil salvo." });
    router.refresh();
  }

  const cover = publicImageUrl("avatars", coverPath);
  const pickError = (text: string) => setMessage({ kind: "error", text });

  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-6 px-4 pb-10" noValidate>
      {cropping ? (
        <ImageCropper
          src={cropping.src}
          aspect={cropping.target === "avatar" ? 1 : 3}
          round={cropping.target === "avatar"}
          outWidth={cropping.target === "avatar" ? 512 : 1500}
          outHeight={cropping.target === "avatar" ? 512 : 500}
          onCancel={() => {
            URL.revokeObjectURL(cropping.src);
            setCropping(null);
          }}
          onDone={async (blob) => {
            try {
              await uploadImage(cropping.target, blob);
              setMessage({ kind: "success", text: cropping.target === "avatar" ? "Foto atualizada." : "Capa atualizada." });
              router.refresh();
            } catch (err) {
              setMessage({ kind: "error", text: friendlyError(err) });
            } finally {
              URL.revokeObjectURL(cropping.src);
              setCropping(null);
            }
          }}
        />
      ) : null}

      {message ? <FormMessage kind={message.kind}>{message.text}</FormMessage> : null}

      <section className="flex flex-col items-center gap-4 rounded-[var(--radius-card)] bg-card p-5">
        <Avatar path={avatarPath} name={form.firstName || profile.username} size={112} ring={form.accentColor} />
        <div className="w-full">
          <p className="mb-2 text-center text-sm text-muted">Foto de perfil</p>
          <ImagePicker onPick={(src) => setCropping({ target: "avatar", src })} onError={pickError} />
        </div>
        {avatarPath ? (
          <button type="button" onClick={() => removeImage("avatar")} className="flex items-center gap-1.5 text-sm text-muted hover:text-minus">
            <Trash2 className="size-4" /> Remover foto
          </button>
        ) : null}
      </section>

      <section className="flex flex-col gap-3 rounded-[var(--radius-card)] bg-card p-5">
        <p className="text-sm text-muted">Capa do perfil</p>
        <div className="h-28 overflow-hidden rounded-2xl bg-bg-2">
          {cover ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={cover} alt="" className="size-full object-cover" />
          ) : (
            <div className="size-full" style={{ background: `linear-gradient(135deg, ${form.accentColor}55, #121212 70%)` }} />
          )}
        </div>
        <ImagePicker cameraFacing="environment" onPick={(src) => setCropping({ target: "cover", src })} onError={pickError} />
        {coverPath ? (
          <button type="button" onClick={() => removeImage("cover")} className="flex items-center gap-1.5 self-center text-sm text-muted hover:text-minus">
            <Trash2 className="size-4" /> Remover capa
          </button>
        ) : null}
      </section>

      <div className="grid grid-cols-2 gap-3">
        <Field label="Nome" name="firstName" value={form.firstName} onChange={(e) => setForm({ ...form, firstName: e.target.value })} error={errors.firstName} />
        <Field label="Sobrenome" name="lastName" value={form.lastName} onChange={(e) => setForm({ ...form, lastName: e.target.value })} error={errors.lastName} />
      </div>
      <TextArea label="Bio" name="bio" maxLength={280} value={form.bio} onChange={(e) => setForm({ ...form, bio: e.target.value })} error={errors.bio} hint={`${form.bio.length}/280`} />

      <fieldset>
        <legend className="mb-2 text-sm font-medium text-muted">Cor de destaque</legend>
        <div className="flex flex-wrap gap-3">
          {ACCENT_COLORS.map((c) => (
            <button
              key={c}
              type="button"
              aria-label={`Cor ${c}`}
              aria-pressed={form.accentColor === c}
              onClick={() => setForm({ ...form, accentColor: c })}
              className="flex size-11 items-center justify-center rounded-full transition active:scale-90"
              style={{ background: c, boxShadow: form.accentColor === c ? `0 0 0 2px #080808, 0 0 0 4px ${c}` : undefined }}
            >
              {form.accentColor === c ? <Check className="size-5 text-bg" /> : null}
            </button>
          ))}
        </div>
      </fieldset>

      <fieldset>
        <legend className="mb-2 text-sm font-medium text-muted">Fundo do app</legend>
        <div className="grid grid-cols-2 gap-3">
          {Object.entries(APP_BACKGROUNDS).map(([key, bg]) => (
            <button
              key={key}
              type="button"
              aria-pressed={form.appBackground === key}
              onClick={() => setForm({ ...form, appBackground: key })}
              className={`h-20 rounded-2xl border p-3 text-left text-sm font-medium transition ${form.appBackground === key ? "border-pink" : "border-line"}`}
              style={{ background: bg.css }}
            >
              {bg.label}
            </button>
          ))}
        </div>
      </fieldset>

      <Button type="submit" loading={saving}>
        Salvar perfil
      </Button>
    </form>
  );
}
