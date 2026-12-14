import type { SupabaseClient } from "@supabase/supabase-js";

/** Envia foto/capa do grupo para group-media/<grupo>/..., grava no grupo e apaga a antiga. */
export async function uploadGroupImage(
  supabase: SupabaseClient,
  groupId: string,
  target: "avatar" | "cover",
  blob: Blob,
  oldPath: string | null,
): Promise<string> {
  const ext = blob.type === "image/webp" ? "webp" : "jpg";
  const path = `${groupId}/${target}-${crypto.randomUUID()}.${ext}`;
  const { error: upErr } = await supabase.storage.from("group-media").upload(path, blob, { contentType: blob.type, cacheControl: "31536000" });
  if (upErr) throw upErr;
  const { error } = await supabase
    .from("groups")
    .update({ [target === "avatar" ? "avatar_path" : "cover_path"]: path })
    .eq("id", groupId);
  if (error) {
    await supabase.storage.from("group-media").remove([path]);
    throw error;
  }
  if (oldPath) await supabase.storage.from("group-media").remove([oldPath]);
  return path;
}
