import { describe, expect, it } from "vitest";
import { enqueue, flushQueue, isNetworkError, readQueue, type KV, type QueuedActivity } from "../src/lib/offlineQueue";
import { durationLabel } from "../src/lib/events";

function memKV(): KV {
  const m = new Map<string, string>();
  return { getItem: (k) => m.get(k) ?? null, setItem: (k, v) => void m.set(k, v) };
}
const item = (id: string, key = "beijo"): QueuedActivity => ({ client_id: id, event_id: "e1", activity_key: key, note: null, queued_at: 0 });

describe("fila offline", () => {
  it("não duplica o mesmo registro", () => {
    const kv = memKV();
    enqueue(kv, item("a"));
    enqueue(kv, item("a"));
    expect(readQueue(kv)).toHaveLength(1);
  });
  it("envia em ordem e para quando cai a conexão", async () => {
    const kv = memKV();
    ["a", "b", "c"].forEach((id, i) => enqueue(kv, item(id, `k${i}`)));
    const seen: string[] = [];
    const r = await flushQueue(kv, async (i) => {
      seen.push(i.client_id);
      return i.client_id === "b" ? "retry" : "ok";
    });
    expect(seen).toEqual(["a", "b"]);
    expect(r).toEqual({ sent: 1, dropped: 0, remaining: 2 });
    expect(readQueue(kv).map((i) => i.client_id)).toEqual(["b", "c"]);
  });
  it("descarta erros definitivos e espera entre botões iguais", async () => {
    const kv = memKV();
    enqueue(kv, item("a"));
    enqueue(kv, item("b"));
    const waits: number[] = [];
    const r = await flushQueue(kv, async (i) => (i.client_id === "a" ? "drop" : "ok"), async (ms) => void waits.push(ms));
    expect(r).toEqual({ sent: 1, dropped: 1, remaining: 0 });
    expect(waits).toEqual([3100]);
  });
  it("reconhece erro de rede", () => {
    expect(isNetworkError(new TypeError("Failed to fetch"))).toBe(true);
    expect(isNetworkError({ message: "FARRA: esta farra já foi encerrada" })).toBe(false);
  });
});

describe("duração", () => {
  it("formata", () => {
    const start = "2026-12-14T22:00:00Z";
    expect(durationLabel(start, "2026-12-14T22:45:00Z")).toBe("45 min");
    expect(durationLabel(start, "2026-12-15T01:05:00Z")).toBe("3h05");
  });
});

import { periodStart } from "../src/lib/events";
describe("períodos do ranking (Brasília)", () => {
  const now = new Date("2026-12-17T02:00:00Z"); // 16/12 23h em Brasília (quarta)
  it("mês, ano, semana", () => {
    expect(periodStart("mes", now)).toBe("2026-12-01T03:00:00.000Z");
    expect(periodStart("ano", now)).toBe("2026-01-01T03:00:00.000Z");
    expect(periodStart("semana", now)).toBe("2026-12-14T03:00:00.000Z");
    expect(periodStart("geral", now)).toBeNull();
  });
});

import { endTimeError } from "../src/lib/validation";
import { remainingLabel } from "../src/lib/events";

describe("horário de término", () => {
  const now = Date.UTC(2026, 11, 14, 23, 0);
  const h = 3600000;
  it("aceita fim no futuro dentro de 24h", () => {
    expect(endTimeError(now - h, now + 4 * h, now)).toBeNull();
  });
  it("recusa fim no passado ou muito em cima", () => {
    expect(endTimeError(now - h, now - h / 2, now)).toMatch(/10 minutos/);
    expect(endTimeError(now, now + 5 * 60000, now)).toMatch(/10 minutos/);
  });
  it("recusa mais de 24 horas", () => {
    expect(endTimeError(now, now + 25 * h, now)).toMatch(/24 horas/);
  });
  it("mostra quanto falta", () => {
    expect(remainingLabel(new Date(now + 130 * 60000).toISOString(), now)).toBe("faltam 2h10");
    expect(remainingLabel(new Date(now + 5 * 60000).toISOString(), now)).toBe("faltam 5 min");
    expect(remainingLabel(new Date(now - 1).toISOString(), now)).toBeNull();
  });
});
