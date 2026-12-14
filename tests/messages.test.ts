import { describe, expect, it } from "vitest";
import { friendlyError } from "../src/lib/errors";
import { notificationText, timeAgo } from "../src/lib/notifications";

describe("mensagens de erro", () => {
  it("traduz erros do Supabase", () => {
    expect(friendlyError({ message: "Invalid login credentials" })).toBe("E-mail ou senha incorretos.");
    expect(friendlyError({ message: "Email not confirmed" })).toMatch(/Confirme seu e-mail/);
    expect(friendlyError(new Error("Failed to fetch"))).toMatch(/Sem conexão/);
  });
  it("repassa mensagens do banco do FARRA", () => {
    expect(friendlyError({ message: "FARRA: você não pode confirmar a própria atividade" })).toBe(
      "Você não pode confirmar a própria atividade",
    );
  });
  it("tem mensagem padrão", () => {
    expect(friendlyError(null)).toMatch(/Algo deu errado/);
  });
});

describe("notificações", () => {
  it("são discretas", () => {
    const t = notificationText({ type: "confirmation.requested", payload: { label: "Beijar alguém" } });
    expect(t).not.toMatch(/beij/i);
  });
  it("tempo relativo", () => {
    const now = Date.parse("2026-12-14T10:00:00Z");
    expect(timeAgo("2026-12-14T09:59:30Z", now)).toBe("agora");
    expect(timeAgo("2026-12-14T09:30:00Z", now)).toBe("30 min");
    expect(timeAgo("2026-12-14T07:00:00Z", now)).toBe("3 h");
  });
});
