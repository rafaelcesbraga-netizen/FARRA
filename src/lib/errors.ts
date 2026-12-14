/** Converte erros do Supabase/Postgres em mensagens claras em português. */
export function friendlyError(err: unknown): string {
  const raw =
    typeof err === "string"
      ? err
      : err && typeof err === "object" && "message" in err
        ? String((err as { message: unknown }).message)
        : "";
  const msg = raw.toLowerCase();

  // mensagens já escritas pelo nosso banco
  const farra = raw.match(/FARRA:\s*(.+)$/);
  if (farra) return farra[1].charAt(0).toUpperCase() + farra[1].slice(1);

  if (msg.includes("invalid login credentials")) return "E-mail ou senha incorretos.";
  if (msg.includes("email not confirmed")) return "Confirme seu e-mail antes de entrar. Procure a mensagem na sua caixa de entrada (e no spam).";
  if (msg.includes("user already registered") || msg.includes("already been registered")) return "Já existe uma conta com este e-mail.";
  if (msg.includes("password should be") || msg.includes("weak password")) return "Senha fraca. Use pelo menos 8 caracteres com letras e números.";
  if (msg.includes("same password") || msg.includes("should be different")) return "A nova senha precisa ser diferente da atual.";
  if (msg.includes("rate limit") || msg.includes("too many") || msg.includes("security purposes")) return "Muitas tentativas seguidas. Espere um minuto e tente de novo.";
  if (msg.includes("database error saving new user")) return "Não foi possível criar a conta. O nome de usuário pode estar em uso.";
  if (msg.includes("duplicate key") && msg.includes("username")) return "Este nome de usuário já está em uso.";
  if (msg.includes("jwt") || msg.includes("session") && msg.includes("missing")) return "Sua sessão expirou. Entre novamente.";
  if (msg.includes("failed to fetch") || msg.includes("network")) return "Sem conexão. Verifique sua internet e tente de novo.";
  if (msg.includes("payload too large") || msg.includes("exceeded the maximum")) return "Imagem grande demais (máximo 5 MB).";
  if (msg.includes("row-level security") || msg.includes("permission denied")) return "Você não tem permissão para isso.";
  return "Algo deu errado. Tente de novo em instantes.";
}
