/** Regra fixa de todo grupo: não dá para apagar nem editar. */
export function FixedConfirmationRule({ compact = false }: { compact?: boolean }) {
  return (
    <div className={`rounded-[var(--radius-card)] border border-pink/25 bg-pink/5 ${compact ? "p-3 text-sm" : "p-4 text-[15px]"} leading-relaxed`}>
      <p className="font-semibold">📌 Regra das confirmações</p>
      <ul className="mt-1.5 flex list-disc flex-col gap-1 pl-5">
        <li>Basta 1 amigo confirmar para os pontos valerem.</li>
        <li>Para negar, precisa de 2 amigos. Se só tiver mais uma pessoa na farra, 1 negação já basta.</li>
        <li>Nos desafios surpresa e no ponto em dobro, o tempo pausa quando alguém diz que cumpriu e só volta a correr se negarem.</li>
        <li>Dá para confirmar mesmo depois que o tempo acabar.</li>
      </ul>
      {compact ? null : <p className="mt-2 text-xs text-muted">Regra fixa do FARRA, vale para todos os grupos.</p>}
    </div>
  );
}
