/**
 * Fila de registros feitos sem internet. Cada registro tem um client_id único:
 * o servidor ignora reenvios, então nunca duplica depois que a conexão volta.
 */
export type QueuedActivity = {
  client_id: string;
  event_id: string;
  activity_key: string;
  note: string | null;
  queued_at: number;
};

export interface KV {
  getItem(k: string): string | null;
  setItem(k: string, v: string): void;
}

const KEY = "farra.offline-queue.v1";

export function readQueue(kv: KV): QueuedActivity[] {
  try {
    const v = JSON.parse(kv.getItem(KEY) ?? "[]");
    return Array.isArray(v) ? v : [];
  } catch {
    return [];
  }
}

function write(kv: KV, items: QueuedActivity[]) {
  kv.setItem(KEY, JSON.stringify(items));
}

export function enqueue(kv: KV, item: QueuedActivity) {
  const items = readQueue(kv);
  if (!items.some((i) => i.client_id === item.client_id)) write(kv, [...items, item]);
}

export function removeFromQueue(kv: KV, clientId: string) {
  write(kv, readQueue(kv).filter((i) => i.client_id !== clientId));
}

export type SendResult = "ok" | "retry" | "drop";

/**
 * Envia a fila em ordem. "retry" para tudo (continua sem internet);
 * "ok" e "drop" (erro definitivo, ex.: farra encerrada) tiram o item da fila.
 */
export async function flushQueue(
  kv: KV,
  send: (item: QueuedActivity) => Promise<SendResult>,
  wait: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
): Promise<{ sent: number; dropped: number; remaining: number }> {
  let sent = 0;
  let dropped = 0;
  let lastKey = "";
  for (const item of readQueue(kv)) {
    // o servidor recusa o mesmo botão em menos de 3 s
    const key = `${item.event_id}:${item.activity_key}`;
    if (key === lastKey) await wait(3100);
    const r = await send(item);
    if (r === "retry") break;
    removeFromQueue(kv, item.client_id);
    if (r === "ok") sent++;
    else dropped++;
    lastKey = key;
  }
  return { sent, dropped, remaining: readQueue(kv).length };
}

export function isNetworkError(err: unknown) {
  const msg = err && typeof err === "object" && "message" in err ? String((err as { message: unknown }).message) : String(err ?? "");
  return /failed to fetch|network|load failed|fetch failed|timeout/i.test(msg);
}
