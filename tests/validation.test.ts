import { describe, expect, it } from "vitest";
import { ageOn, completeProfileSchema, normalizeUsername, signUpSchema } from "../src/lib/validation";

const valid = {
  firstName: "Rafa",
  lastName: "Braga",
  username: "@Rafa.Braga",
  email: "Rafa@Exemplo.com ",
  password: "farra2026",
  confirmPassword: "farra2026",
  birthDate: "1999-05-01",
  bio: "",
};

describe("cadastro", () => {
  it("aceita dados válidos e normaliza username e e-mail", () => {
    const r = signUpSchema.parse(valid);
    expect(r.username).toBe("rafa.braga");
    expect(r.email).toBe("rafa@exemplo.com");
  });
  it("rejeita senhas diferentes", () => {
    const r = signUpSchema.safeParse({ ...valid, confirmPassword: "outra2026" });
    expect(r.success).toBe(false);
    expect(r.error?.issues[0].path).toEqual(["confirmPassword"]);
  });
  it("rejeita senha fraca", () => {
    expect(signUpSchema.safeParse({ ...valid, password: "abc", confirmPassword: "abc" }).success).toBe(false);
    expect(signUpSchema.safeParse({ ...valid, password: "somenteletras", confirmPassword: "somenteletras" }).success).toBe(false);
  });
  it("rejeita username inválido", () => {
    for (const u of ["ab", "nome com espaço", "ação", "a".repeat(21)]) {
      expect(signUpSchema.safeParse({ ...valid, username: u }).success).toBe(false);
    }
  });
  it("exige 18 anos", () => {
    const today = new Date();
    const y = today.getFullYear() - 17;
    expect(signUpSchema.safeParse({ ...valid, birthDate: `${y}-01-01` }).success).toBe(false);
  });
  it("completar perfil exige data", () => {
    expect(completeProfileSchema.safeParse({ username: "kim", birthDate: "", firstName: "Kim", lastName: "" }).success).toBe(false);
  });
});

describe("idade", () => {
  it("conta aniversário corretamente", () => {
    const today = new Date(2026, 11, 14); // 14/12/2026
    expect(ageOn("2008-12-14", today)).toBe(18);
    expect(ageOn("2008-12-15", today)).toBe(17);
    expect(ageOn("2009-01-01", today)).toBe(17);
  });
  it("normaliza username", () => {
    expect(normalizeUsername("  @Kim_01 ")).toBe("kim_01");
  });
});
