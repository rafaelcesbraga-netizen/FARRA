/** Aparece na hora em que a pessoa toca num botão, enquanto a próxima tela carrega. */
export default function Loading() {
  return (
    <div className="px-5 pt-6" aria-busy="true" aria-label="Carregando">
      <div className="h-8 w-40 skeleton rounded-xl" />
      <div className="mt-6 h-32 skeleton rounded-3xl" />
      <div className="mt-4 space-y-3">
        {[0, 1, 2].map((i) => (
          <div key={i} className="h-16 skeleton rounded-2xl" />
        ))}
      </div>
    </div>
  );
}
