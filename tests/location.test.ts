import { describe, expect, it } from "vitest";
import { distanceMeters, mapsUrl, shouldSend } from "../src/lib/location";

describe("localização", () => {
  const paulista = { lat: -23.5614, lng: -46.6559 };
  const se = { lat: -23.5503, lng: -46.6339 };
  it("calcula distância", () => {
    const d = distanceMeters(paulista, se);
    expect(d).toBeGreaterThan(2400);
    expect(d).toBeLessThan(2700);
    expect(distanceMeters(se, se)).toBe(0);
  });
  it("só envia quando vale a pena", () => {
    const now = 1_000_000;
    expect(shouldSend(null, se, now)).toBe(true);
    expect(shouldSend({ ...se, at: now - 5_000 }, paulista, now)).toBe(false); // cedo demais
    expect(shouldSend({ ...se, at: now - 12_000 }, paulista, now)).toBe(true); // andou
    expect(shouldSend({ ...se, at: now - 12_000 }, se, now)).toBe(false); // parado
    expect(shouldSend({ ...se, at: now - 61_000 }, se, now)).toBe(true); // sinal de vida
  });
  it("monta link do Maps", () => {
    expect(mapsUrl(se)).toBe("https://www.google.com/maps/search/?api=1&query=-23.550300,-46.633900");
  });
});

import { pushSupport, urlBase64ToUint8Array } from "../src/lib/push";

describe("notificações no celular", () => {
  const iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)";
  it("iPhone precisa estar instalado na Tela de Início", () => {
    expect(pushSupport({ ua: iphone, standalone: false, hasPush: false, hasSW: true })).toBe("ios-needs-install");
    expect(pushSupport({ ua: iphone, standalone: true, hasPush: true, hasSW: true })).toBe("ok");
  });
  it("Android/computador funcionam direto", () => {
    expect(pushSupport({ ua: "Mozilla/5.0 (Linux; Android 15)", standalone: false, hasPush: true, hasSW: true })).toBe("ok");
    expect(pushSupport({ ua: "Mozilla/5.0 (Linux; Android 15)", standalone: false, hasPush: false, hasSW: true })).toBe("unsupported");
  });
  it("converte a chave", () => {
    expect(Array.from(urlBase64ToUint8Array("AQID"))).toEqual([1, 2, 3]);
  });
});
