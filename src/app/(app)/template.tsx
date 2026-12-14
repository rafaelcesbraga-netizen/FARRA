/** Cada tela nova entra com um leve deslizar (o template remonta a cada navegação). */
export default function Template({ children }: { children: React.ReactNode }) {
  return <div className="animate-page">{children}</div>;
}
