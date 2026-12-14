/** Aparece na hora em que a pessoa toca num botão, enquanto a próxima tela carrega. */
export default function Loading() {
  return (
    <div className="px-5 pt-6" aria-busy="true" aria-label="Carregando">
      <div className="h-8 w-40 animate-pulse rounded-xl bg-white/10" />
      <div className="mt-6 h-32 animate-pulse rounded-3xl bg-white/[0.06]" />
      <div className="mt-4 space-y-3">
        {[0, 1, 2].map((i) => (
          <div key={i} className="h-16 animate-pulse rounded-2xl bg-white/[0.05]" />
        ))}
      </div>
    </div>
  );
}
