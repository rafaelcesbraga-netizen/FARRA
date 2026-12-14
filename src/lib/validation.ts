import { z } from "zod";

export const USERNAME_RE = /^[a-z0-9_.]{3,20}$/;

export function normalizeUsername(v: string) {
  return v.trim().toLowerCase().replace(/^@/, "");
}

/** Idade em anos completos na data `today`. */
export function ageOn(birth: string, today = new Date()): number {
  const [y, m, d] = birth.split("-").map(Number);
  if (!y || !m || !d) return NaN;
  let age = today.getFullYear() - y;
  const beforeBirthday = today.getMonth() + 1 < m || (today.getMonth() + 1 === m && today.getDate() < d);
  if (beforeBirthday) age -= 1;
  return age;
}

export const MIN_AGE = 18;

const username = z
  .string()
  .transform(normalizeUsername)
  .refine((v) => USERNAME_RE.test(v), "Use de 3 a 20 caracteres: letras minúsculas, números, ponto ou _");

const birthDate = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, "Informe sua data de nascimento")
  .refine((v) => {
    const a = ageOn(v);
    return Number.isFinite(a) && a < 120;
  }, "Data inválida")
  .refine((v) => ageOn(v) >= MIN_AGE, `O FARRA é só para maiores de ${MIN_AGE} anos`);

export const password = z
  .string()
  .min(8, "A senha precisa ter pelo menos 8 caracteres")
  .max(72, "Senha longa demais")
  .refine((v) => /[A-Za-z]/.test(v) && /\d/.test(v), "Use letras e números na senha");

export const signUpSchema = z
  .object({
    firstName: z.string().trim().min(1, "Informe seu nome").max(40),
    lastName: z.string().trim().min(1, "Informe seu sobrenome").max(60),
    username,
    email: z.string().trim().toLowerCase().email("E-mail inválido"),
    password,
    confirmPassword: z.string(),
    birthDate,
    bio: z.string().trim().max(280, "Bio com no máximo 280 caracteres").optional().default(""),
  })
  .refine((d) => d.password === d.confirmPassword, {
    message: "As senhas não são iguais",
    path: ["confirmPassword"],
  });

export const profileSchema = z.object({
  firstName: z.string().trim().min(1, "Informe seu nome").max(40),
  lastName: z.string().trim().max(60),
  bio: z.string().trim().max(280, "Bio com no máximo 280 caracteres"),
  accentColor: z.string().regex(/^#[0-9A-Fa-f]{6}$/),
  appBackground: z.string().max(40),
});

export const completeProfileSchema = z.object({
  username,
  birthDate,
  firstName: z.string().trim().min(1, "Informe seu nome").max(40),
  lastName: z.string().trim().max(60),
});

export const newPasswordSchema = z
  .object({ password, confirmPassword: z.string() })
  .refine((d) => d.password === d.confirmPassword, {
    message: "As senhas não são iguais",
    path: ["confirmPassword"],
  });

/** Primeiro erro por campo, pronto para mostrar no formulário. */
export function fieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? "form");
    out[key] ??= issue.message;
  }
  return out;
}

export const groupSchema = z.object({
  name: z.string().trim().min(2, "Dê um nome com pelo menos 2 letras").max(50, "Máximo de 50 caracteres"),
  description: z.string().trim().max(500, "Máximo de 500 caracteres"),
  rulesText: z.string().trim().max(2000, "Máximo de 2000 caracteres"),
});

export const eventSchema = z.object({
  groupId: z.string().uuid("Escolha um grupo"),
  name: z.string().trim().min(2, "Dê um nome para a farra").max(80, "Máximo de 80 caracteres"),
  eventType: z.string(),
  startsAt: z
    .string()
    .min(1, "Informe quando começou")
    .refine((v) => !Number.isNaN(new Date(v).getTime()), "Data inválida")
    .refine((v) => new Date(v).getTime() <= Date.now() + 5 * 60000, "A farra não pode começar no futuro"),
  endsAt: z.string().min(1, "Diga que horas a farra acaba"),
  location: z.string().trim().max(120),
  description: z.string().trim().max(1000),
}).superRefine((v, ctx) => {
  const msg = endTimeError(new Date(v.startsAt).getTime(), new Date(v.endsAt).getTime());
  if (msg && v.endsAt) ctx.addIssue({ code: "custom", path: ["endsAt"], message: msg });
});

export const MAX_EVENT_HOURS = 24;

/** Confere o horário de término. Devolve a mensagem de erro, ou null se estiver tudo certo. */
export function endTimeError(startMs: number, endMs: number, now = Date.now()) {
  if (Number.isNaN(endMs)) return "Horário inválido";
  if (endMs <= now + 10 * 60000) return "O fim precisa ser pelo menos 10 minutos depois de agora";
  if (!Number.isNaN(startMs) && endMs > startMs + MAX_EVENT_HOURS * 3600000) return `A farra pode durar no máximo ${MAX_EVENT_HOURS} horas`;
  return null;
}

export const customActivitySchema = z.object({
  label: z.string().trim().min(1, "Dê um nome").max(40, "Máximo de 40 caracteres"),
  points: z.number().min(-10, "Entre -10 e +10").max(10, "Entre -10 e +10"),
});

/** Gera a chave interna de uma atividade personalizada a partir do nome. */
export function activityKeyFrom(label: string) {
  const base = label
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "")
    .slice(0, 30);
  return `c_${base || "atividade"}`;
}
