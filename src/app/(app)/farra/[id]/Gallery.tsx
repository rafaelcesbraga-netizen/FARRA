"use client";

import { useConfirm } from "@/components/ui/useConfirm";
import { Avatar } from "@/components/ui/Avatar";
import { friendlyError } from "@/lib/errors";
import { timeAgo } from "@/lib/notifications";
import { resizePhoto } from "@/lib/photoResize";
import { durationClock, isVideoFile, MAX_VIDEO_SECONDS, readVideo, videoContentType, videoExtension, videoProblem } from "@/lib/video";
import { createClient } from "@/lib/supabase/client";
import type { MiniProfile, Photo } from "@/lib/types";
import { Camera, Download, Heart, ImagePlus, MessageCircle, Play, Trash2, Flag } from "lucide-react";
import "photoswipe/style.css";
import { useCallback, useEffect, useRef, useState } from "react";
import { Sheet } from "./Sheet";

type Comment = { id: string; target_id: string; author_id: string; body: string; created_at: string };

const BUCKET = "event-photos";
const isVideo = (p: Photo) => p.media_type === "video";
const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");

export function Gallery({
  eventId,
  me,
  canUpload,
  canModerate,
  personById,
  onToast,
}: {
  eventId: string;
  me: string;
  canUpload: boolean;
  canModerate: boolean;
  personById: Map<string, MiniProfile>;
  onToast: (text: string, error?: boolean) => void;
}) {
  const supabase = createClient();
  const [photos, setPhotos] = useState<Photo[]>([]);
  const [urls, setUrls] = useState<Record<string, string>>({});
  const [posters, setPosters] = useState<Record<string, string>>({});
  const [likes, setLikes] = useState<{ photo_id: string; user_id: string }[]>([]);
  const [comments, setComments] = useState<Comment[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [uploading, setUploading] = useState<{ done: number; total: number } | null>(null);
  const [detail, setDetail] = useState<string | null>(null);
  const galleryInput = useRef<HTMLInputElement>(null);
  const cameraInput = useRef<HTMLInputElement>(null);
  const pswpRef = useRef<{ close: () => void } | null>(null);

  const load = useCallback(async () => {
    const { data } = await supabase.from("photos").select("*").eq("event_id", eventId).order("taken_at");
    const list = (data ?? []) as Photo[];
    setPhotos(list);
    if (list.length) {
      const ids = list.map((p) => p.id);
      const withPoster = list.filter((p) => isVideo(p) && p.poster_path);
      const [signed, signedPosters, lk, cm] = await Promise.all([
        supabase.storage.from(BUCKET).createSignedUrls(list.map((p) => p.storage_path), 3600),
        withPoster.length ? supabase.storage.from(BUCKET).createSignedUrls(withPoster.map((p) => p.poster_path!), 3600) : Promise.resolve({ data: [] as { signedUrl: string }[] }),
        supabase.from("photo_likes").select("photo_id, user_id").in("photo_id", ids),
        supabase.from("comments").select("id, target_id, author_id, body, created_at").eq("event_id", eventId).eq("target_type", "photo").order("created_at"),
      ]);
      const map: Record<string, string> = {};
      signed.data?.forEach((s, i) => {
        if (s.signedUrl) map[list[i].id] = s.signedUrl;
      });
      setUrls(map);
      const pmap: Record<string, string> = {};
      signedPosters.data?.forEach((s, i) => {
        if (s.signedUrl) pmap[withPoster[i].id] = s.signedUrl;
      });
      setPosters(pmap);
      setLikes((lk.data ?? []) as { photo_id: string; user_id: string }[]);
      setComments((cm.data ?? []) as Comment[]);
    }
    setLoaded(true);
  }, [supabase, eventId]);

  useEffect(() => {
    const t = setTimeout(load, 0);
    const channel = supabase
      .channel(`fotos:${eventId}`)
      .on("postgres_changes", { event: "*", schema: "public", table: "photos", filter: `event_id=eq.${eventId}` }, () => load())
      .subscribe();
    return () => {
      clearTimeout(t);
      supabase.removeChannel(channel);
    };
  }, [supabase, eventId, load]);

  async function upload(files: FileList | null) {
    if (!files?.length) return;
    const list = Array.from(files).slice(0, 20);
    setUploading({ done: 0, total: list.length });
    let ok = 0;
    let videos = 0;
    for (const file of list) {
      try {
        if (isVideoFile(file)) {
          await uploadVideo(file);
          ok++;
          videos++;
          setUploading((u) => (u ? { ...u, done: u.done + 1 } : u));
          continue;
        }
        const { blob, width, height } = await resizePhoto(file);
        const path = `${eventId}/${me}/${crypto.randomUUID()}.${blob.type === "image/webp" ? "webp" : "jpg"}`;
        const { error: upErr } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: blob.type });
        if (upErr) throw upErr;
        const { error } = await supabase.from("photos").insert({ event_id: eventId, uploader_id: me, storage_path: path, width, height });
        if (error) {
          await supabase.storage.from(BUCKET).remove([path]);
          throw error;
        }
        ok++;
      } catch (err) {
        onToast(err instanceof Error && !("code" in err) ? err.message : friendlyError(err), true);
      }
      setUploading((u) => (u ? { ...u, done: u.done + 1 } : u));
    }
    setUploading(null);
    if (ok) onToast(ok === 1 ? (videos ? "Vídeo publicado no álbum" : "Foto publicada no álbum") : `${ok} itens publicados no álbum`);
    load();
  }

  /** Vídeo curto: confere duração e tamanho, tira uma capa e envia os dois. */
  async function uploadVideo(file: File) {
    const meta = await readVideo(file);
    const problem = videoProblem(meta.duration, file.size);
    if (problem) throw new Error(problem);
    const id = crypto.randomUUID();
    const ext = videoExtension(file);
    const path = `${eventId}/${me}/${id}.${ext}`;
    const posterPath = meta.poster ? `${eventId}/${me}/${id}-capa.jpg` : null;
    const { error: upErr } = await supabase.storage.from(BUCKET).upload(path, file, { contentType: videoContentType(ext) });
    if (upErr) throw upErr;
    if (posterPath && meta.poster) await supabase.storage.from(BUCKET).upload(posterPath, meta.poster, { contentType: "image/jpeg" });
    const { error } = await supabase.from("photos").insert({
      event_id: eventId,
      uploader_id: me,
      storage_path: path,
      media_type: "video",
      poster_path: posterPath,
      duration_s: Math.round(meta.duration * 100) / 100,
      width: meta.width || null,
      height: meta.height || null,
    });
    if (error) {
      await supabase.storage.from(BUCKET).remove(posterPath ? [path, posterPath] : [path]);
      throw error;
    }
  }

  const likeCount = (id: string) => likes.filter((l) => l.photo_id === id).length;
  const iLiked = (id: string) => likes.some((l) => l.photo_id === id && l.user_id === me);

  async function toggleLike(id: string) {
    if (iLiked(id)) {
      setLikes((s) => s.filter((l) => !(l.photo_id === id && l.user_id === me)));
      await supabase.from("photo_likes").delete().eq("photo_id", id).eq("user_id", me);
    } else {
      setLikes((s) => [...s, { photo_id: id, user_id: me }]);
      if ("vibrate" in navigator) navigator.vibrate?.(10);
      await supabase.from("photo_likes").insert({ photo_id: id, user_id: me });
    }
  }

  async function open(index: number) {
    const { default: PhotoSwipe } = await import("photoswipe");
    const pswp = new PhotoSwipe({
      dataSource: photos.map((p) =>
        isVideo(p)
          ? {
              html: `<div class="farra-video"><video src="${esc(urls[p.id] ?? "")}"${posters[p.id] ? ` poster="${esc(posters[p.id])}"` : ""} controls playsinline preload="metadata"></video></div>`,
              photoId: p.id,
            }
          : { src: urls[p.id], width: p.width ?? 1600, height: p.height ?? 1600, alt: p.caption ?? "Foto da farra", photoId: p.id },
      ),
      index,
      bgOpacity: 0.96,
      showHideAnimationType: "fade",
      closeTitle: "Fechar",
      zoomTitle: "Zoom",
      arrowPrevTitle: "Anterior",
      arrowNextTitle: "Próxima",
      errorMsg: "A foto não carregou",
    });
    pswp.on("uiRegister", () => {
      pswp.ui?.registerElement({
        name: "farra-details",
        order: 9,
        isButton: true,
        appendTo: "bar",
        title: "Curtir e comentar",
        html: '<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" style="margin:14px"><path d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z"/></svg>',
        onClick: () => {
          const id = (pswp.currSlide?.data as { photoId?: string } | undefined)?.photoId;
          if (id) setDetail(id);
        },
      });
    });
    // vídeo para de tocar quando passa para o próximo ou fecha
    const pauseAll = () => pswp.element?.querySelectorAll("video").forEach((v) => v.pause());
    pswp.on("change", pauseAll);
    pswp.on("close", () => {
      pauseAll();
      pswpRef.current = null;
      setDetail(null);
    });
    pswp.init();
    pswpRef.current = pswp;
  }

  const current = photos.find((p) => p.id === detail);

  return (
    <section className="mt-7 px-4">
      <div className="mb-3 flex items-center justify-between">
        <h2 className="text-lg font-bold">Álbum {photos.length ? <span className="text-muted">({photos.length})</span> : null}</h2>
        {canUpload ? (
          <div className="flex gap-2">
            <button type="button" onClick={() => cameraInput.current?.click()} aria-label="Tirar foto" className="flex size-10 items-center justify-center rounded-full bg-card text-pink">
              <Camera className="size-5" />
            </button>
            <button type="button" onClick={() => galleryInput.current?.click()} aria-label="Escolher fotos ou vídeos" className="flex size-10 items-center justify-center rounded-full bg-card text-pink">
              <ImagePlus className="size-5" />
            </button>
            <input ref={galleryInput} type="file" accept="image/*,video/*" multiple className="hidden" onChange={(e) => (upload(e.target.files), (e.target.value = ""))} />
            <input ref={cameraInput} type="file" accept="image/*,video/*" capture="environment" className="hidden" onChange={(e) => (upload(e.target.files), (e.target.value = ""))} />
          </div>
        ) : null}
      </div>

      {uploading ? (
        <div className="mb-3 overflow-hidden rounded-full bg-card">
          <div className="bg-pink/30 px-4 py-2 text-xs transition-all" style={{ width: `${Math.max(15, (uploading.done / uploading.total) * 100)}%` }}>
            Enviando {Math.min(uploading.done + 1, uploading.total)} de {uploading.total}…
          </div>
        </div>
      ) : null}

      {!loaded ? (
        <div className="grid grid-cols-3 gap-1">
          {[0, 1, 2].map((i) => (
            <div key={i} className="skeleton aspect-square rounded-lg" />
          ))}
        </div>
      ) : photos.length ? (
        <div className="grid grid-cols-3 gap-1">
          {photos.map((p, i) => (
            <button key={p.id} type="button" onClick={() => open(i)} className="relative aspect-square overflow-hidden rounded-lg bg-card">
              {isVideo(p) ? (
                posters[p.id] ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={posters[p.id]} alt={p.caption ?? "Vídeo da farra"} loading="lazy" className="size-full object-cover" />
                ) : urls[p.id] ? (
                  <video src={urls[p.id]} muted playsInline preload="metadata" className="size-full object-cover" />
                ) : null
              ) : urls[p.id] ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={urls[p.id]} alt={p.caption ?? "Foto da farra"} loading="lazy" className="size-full object-cover" />
              ) : null}
              {isVideo(p) ? (
                <span className="absolute right-1 top-1 flex items-center gap-0.5 rounded-full bg-black/60 px-1.5 py-0.5 text-[10px] font-semibold">
                  <Play className="size-3" fill="white" /> {durationClock(Number(p.duration_s ?? 0))}
                </span>
              ) : null}
              {likeCount(p.id) ? (
                <span className="absolute bottom-1 left-1 flex items-center gap-0.5 rounded-full bg-black/60 px-1.5 py-0.5 text-[10px]">
                  <Heart className="size-3 text-pink" fill="#FFB6D5" /> {likeCount(p.id)}
                </span>
              ) : null}
            </button>
          ))}
        </div>
      ) : (
        <p className="rounded-[var(--radius-card)] border border-dashed border-line px-4 py-6 text-center text-sm text-muted">
          {canUpload ? `Nenhuma foto ainda. Toque na câmera para começar o álbum da noite. Vídeos de até ${MAX_VIDEO_SECONDS}s também valem.` : "Nenhuma foto nesta farra."}
        </p>
      )}

      {current ? (
        <PhotoDetail
          photo={current}
          url={urls[current.id]}
          me={me}
          canModerate={canModerate}
          uploader={personById.get(current.uploader_id)}
          personById={personById}
          liked={iLiked(current.id)}
          likes={likeCount(current.id)}
          comments={comments.filter((c) => c.target_id === current.id)}
          onLike={() => toggleLike(current.id)}
          onClose={() => setDetail(null)}
          onChanged={(msg) => {
            if (msg) onToast(msg);
            load();
          }}
          onDeleted={() => {
            setDetail(null);
            pswpRef.current?.close();
            onToast("Apagado do álbum");
            load();
          }}
          onError={(e) => onToast(friendlyError(e), true)}
        />
      ) : null}
    </section>
  );
}

function PhotoDetail(props: {
  photo: Photo;
  url: string | undefined;
  me: string;
  canModerate: boolean;
  uploader: MiniProfile | undefined;
  personById: Map<string, MiniProfile>;
  liked: boolean;
  likes: number;
  comments: Comment[];
  onLike: () => void;
  onClose: () => void;
  onChanged: (msg?: string) => void;
  onDeleted: () => void;
  onError: (e: unknown) => void;
}) {
  const { photo, me } = props;
  const supabase = createClient();
  const mine = photo.uploader_id === me;
  const [caption, setCaption] = useState(photo.caption ?? "");
  const [text, setText] = useState("");
  const [confirm, confirmUi] = useConfirm("z-[100002]");
  const [busy, setBusy] = useState(false);
  const name = (p?: MiniProfile) => (p ? p.first_name || p.username : "Alguém");
  const noun = isVideo(photo) ? "vídeo" : "foto";
  const thisOne = isVideo(photo) ? "este vídeo" : "esta foto";

  async function send() {
    const body = text.trim();
    if (!body) return;
    setBusy(true);
    const { error } = await supabase.from("comments").insert({ target_type: "photo", target_id: photo.id, event_id: photo.event_id, author_id: me, body: body.slice(0, 500) });
    setBusy(false);
    if (error) return props.onError(error);
    setText("");
    props.onChanged();
  }

  async function remove() {
    if (!(await confirm({ title: `Apagar ${thisOne}?`, text: "Sai do álbum para todo mundo.", confirmLabel: `Apagar ${noun}`, danger: true }))) return;
    const { error } = await supabase.from("photos").delete().eq("id", photo.id);
    if (error) return props.onError(error);
    if (mine) await supabase.storage.from(BUCKET).remove(photo.poster_path ? [photo.storage_path, photo.poster_path] : [photo.storage_path]);
    props.onDeleted();
  }

  return (
    <Sheet title={isVideo(photo) ? "Vídeo" : "Foto"} onClose={props.onClose} z="z-[100001]">
      {confirmUi}
      <div className="flex items-center gap-3">
        <Avatar path={props.uploader?.avatar_path} name={name(props.uploader)} size={32} />
        <p className="flex-1 text-sm">
          <span className="font-semibold">{name(props.uploader)}</span> <span className="text-muted">· {timeAgo(photo.created_at)}</span>
        </p>
        <button type="button" onClick={props.onLike} className="flex items-center gap-1.5 rounded-full bg-card px-3 py-1.5 text-sm" aria-pressed={props.liked}>
          <Heart className={`size-4 ${props.liked ? "text-pink" : ""}`} fill={props.liked ? "#FFB6D5" : "none"} /> {props.likes}
        </button>
      </div>

      {mine ? (
        <div className="mt-4 flex gap-2">
          <input
            value={caption}
            onChange={(e) => setCaption(e.target.value)}
            maxLength={280}
            placeholder="Escreva uma legenda"
            className="h-11 min-w-0 flex-1 rounded-2xl border border-line bg-card px-3 text-base outline-none focus:border-pink"
          />
          <button
            type="button"
            className="rounded-full bg-pink px-4 text-sm font-semibold text-bg"
            onClick={async () => {
              const { error } = await supabase.from("photos").update({ caption: caption.trim() || null }).eq("id", photo.id);
              if (error) return props.onError(error);
              props.onChanged("Legenda salva");
            }}
          >
            Salvar
          </button>
        </div>
      ) : photo.caption ? (
        <p className="mt-3 text-[15px]">{photo.caption}</p>
      ) : null}

      <div className="mt-5">
        <p className="mb-2 flex items-center gap-1.5 text-sm font-semibold">
          <MessageCircle className="size-4" /> Comentários
        </p>
        <ul className="flex flex-col gap-2">
          {props.comments.map((c) => (
            <li key={c.id} className="text-sm">
              <span className="font-semibold">{name(props.personById.get(c.author_id))}</span> {c.body}
            </li>
          ))}
          {!props.comments.length ? <li className="text-sm text-muted">Seja o primeiro a comentar.</li> : null}
        </ul>
        <form
          className="mt-3 flex gap-2"
          onSubmit={(e) => {
            e.preventDefault();
            send();
          }}
        >
          <input
            value={text}
            onChange={(e) => setText(e.target.value)}
            maxLength={500}
            placeholder="Comentar…"
            className="h-11 min-w-0 flex-1 rounded-2xl border border-line bg-card px-3 text-base outline-none focus:border-pink"
          />
          <button type="submit" disabled={busy || !text.trim()} className="rounded-full bg-pink px-4 text-sm font-semibold text-bg disabled:opacity-40">
            Enviar
          </button>
        </form>
      </div>

      <div className="mt-6 flex flex-col gap-2 text-sm">
        {mine ? (
          <label className="flex items-center justify-between rounded-2xl bg-card px-4 py-3">
            <span>Permitir que a galera baixe {thisOne}</span>
            <input
              type="checkbox"
              checked={photo.allow_download}
              onChange={async (e) => {
                const { error } = await supabase.from("photos").update({ allow_download: e.target.checked }).eq("id", photo.id);
                if (error) return props.onError(error);
                props.onChanged();
              }}
              className="size-5 accent-[#FFB6D5]"
            />
          </label>
        ) : null}
        {mine && photo.removal_requested_by.length ? (
          <p className="rounded-2xl border border-minus/30 bg-minus/5 px-4 py-3 text-minus">
            {photo.removal_requested_by.length === 1 ? "Uma pessoa pediu" : `${photo.removal_requested_by.length} pessoas pediram`} para tirar {thisOne} do álbum.
          </p>
        ) : null}
        {(mine || photo.allow_download) && props.url ? (
          <a href={props.url} download target="_blank" rel="noreferrer" className="flex items-center gap-2 rounded-2xl bg-card px-4 py-3">
            <Download className="size-4" /> Baixar {noun}
          </a>
        ) : null}
        {mine || props.canModerate ? (
          <button type="button" onClick={remove} className="flex items-center gap-2 rounded-2xl bg-card px-4 py-3 text-left text-minus">
            <Trash2 className="size-4" /> Apagar {noun}
          </button>
        ) : (
          <button
            type="button"
            disabled={photo.removal_requested_by.includes(me)}
            onClick={async () => {
              const { error } = await supabase.rpc("request_photo_removal", { p_photo_id: photo.id });
              if (error) return props.onError(error);
              props.onChanged("Pedido enviado só para quem postou");
            }}
            className="flex items-center gap-2 rounded-2xl bg-card px-4 py-3 text-left text-muted disabled:opacity-50"
          >
            <Flag className="size-4" /> {photo.removal_requested_by.includes(me) ? `Você já pediu para tirar ${thisOne}` : `Apareço ${isVideo(photo) ? "neste vídeo" : "nesta foto"} e quero que tire`}
          </button>
        )}
      </div>
    </Sheet>
  );
}
