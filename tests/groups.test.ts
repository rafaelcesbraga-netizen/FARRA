import { describe, expect, it } from "vitest";
import { expiresLabel, inviteState, inviteUrl, parseInviteCode } from "../src/lib/groups";

describe("convites", () => {
  const now = Date.parse("2026-12-14T12:00:00Z");
  it("estado do convite", () => {
    const base = { revoked_at: null, expires_at: "2026-12-20T00:00:00Z", max_uses: null, uses: 0 };
    expect(inviteState(base, now)).toBe("active");
    expect(inviteState({ ...base, revoked_at: "2026-12-13T00:00:00Z" }, now)).toBe("revoked");
    expect(inviteState({ ...base, expires_at: "2026-12-13T00:00:00Z" }, now)).toBe("expired");
    expect(inviteState({ ...base, max_uses: 2, uses: 2 }, now)).toBe("used_up");
  });
  it("lê código digitado ou link colado", () => {
    expect(parseInviteCode(" ab12cd34 ")).toBe("AB12CD34");
    expect(parseInviteCode("https://farra.app/convite/AB12CD34")).toBe("AB12CD34");
    expect(parseInviteCode("ab-12 cd")).toBe("AB12CD");
  });
  it("monta link", () => {
    expect(inviteUrl("https://farra.app/", "X1")).toBe("https://farra.app/convite/X1");
  });
  it("prazo", () => {
    expect(expiresLabel("2026-12-21T12:00:00Z", now)).toBe("expira em 7 dias");
    expect(expiresLabel("2026-12-15T12:00:00Z", now)).toBe("expira em 1 dia");
    expect(expiresLabel("2026-12-14T15:00:00Z", now)).toBe("expira em 3 h");
  });
});

import { fitWithin } from "../src/lib/photoResize";
describe("redimensionar foto", () => {
  it("mantém proporção", () => {
    expect(fitWithin(4000, 3000, 2048)).toEqual({ width: 2048, height: 1536 });
    expect(fitWithin(1080, 1920, 2048)).toEqual({ width: 1080, height: 1920 });
    expect(fitWithin(3000, 6000, 2048)).toEqual({ width: 1024, height: 2048 });
  });
});
