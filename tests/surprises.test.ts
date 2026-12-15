import { describe, expect, it } from "vitest";
import { isChallengeRule, liveSurprise, mmss, secondsLeft } from "../src/lib/surprises";

const now = Date.parse("2026-12-15T23:00:00Z");

describe("surpresas", () => {
  it("conta o tempo que falta", () => {
    expect(secondsLeft({ status: "active", deadline: "2026-12-15T23:20:00Z", remaining_s: null }, now)).toBe(1200);
    expect(secondsLeft({ status: "active", deadline: "2026-12-15T22:59:00Z", remaining_s: null }, now)).toBe(0);
  });
  it("pausado congela o tempo", () => {
    expect(secondsLeft({ status: "paused", deadline: null, remaining_s: 754.4 }, now)).toBe(754);
  });
  it("formata mm:ss", () => {
    expect(mmss(754)).toBe("12:34");
    expect(mmss(5)).toBe("0:05");
    expect(mmss(-3)).toBe("0:00");
  });
  it("acha a surpresa no ar", () => {
    const old = { status: "won" as const, deadline: null, remaining_s: null };
    const done = { status: "active" as const, deadline: "2026-12-15T22:00:00Z", remaining_s: null };
    const live = { status: "active" as const, deadline: "2026-12-15T23:05:00Z", remaining_s: null };
    expect(liveSurprise([old, done], now)).toBeNull();
    expect(liveSurprise([old, done, live], now)).toBe(live);
  });
  it("reconhece atividade de desafio", () => {
    expect(isChallengeRule("desafio_rodada")).toBe(true);
    expect(isChallengeRule("beijo")).toBe(false);
  });
});
