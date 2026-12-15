# FARRA — Toda noite tem uma história.

Rede social privada e gamificada para grupos de amigos.
Next.js 16 + TypeScript + Tailwind CSS 4 + Supabase (PostgreSQL, Auth, Storage, Realtime).

---

## O que já funciona (etapas 1 a 4)

| Parte | Situação |
|---|---|
| Banco de dados completo (21 tabelas, RLS, pontuação, rankings, convites, auditoria) | ✅ pronto e testado |
| Cadastro, login, sessão persistente, logout | ✅ pronto |
| Verificação de e-mail e recuperação de senha | ✅ pronto |
| Login com Google | ✅ pronto (precisa ativar no Supabase, passo 6) |
| Perfil: foto (galeria ou câmera, com recorte), capa, bio, cor de destaque, fundo do app | ✅ pronto |
| Configurações: trocar senha, trocar @, notificações, privacidade, excluir conta | ✅ pronto |
| Início: pontuação, posições, farras, sequência de fins de semana | ✅ pronto (mostra zero até existirem farras) |
| Central de notificações em tempo real | ✅ pronto |
| Grupos: criar (foto, capa, descrição, regras), editar, arquivar, ranking do grupo | ✅ pronto |
| Membros: nomear/remover admins, remover membros, sair, passar a posse | ✅ pronto |
| Convites: link, código, QR Code, busca por @, prazo de validade, revogar | ✅ pronto |
| Criar farra (inclusive com data no passado), escolher participantes | ✅ pronto |
| Tela da farra ao vivo: botões grandes, desfazer, vibração, atividade personalizada | ✅ pronto |
| Confirmação por amigos (confirmar, recusar, contestar) e ranking ao vivo | ✅ pronto |
| Registros sem internet ficam na fila e enviam depois, sem duplicar | ✅ pronto |
| Pedido de ajuda discreto para um amigo, encerrar farra com pódio | ✅ pronto |
| Ranking geral/mês/semana/ano, por grupo, com pódio | ✅ pronto |
| Álbum privado de cada farra: várias fotos, câmera, tela cheia com zoom e gestos (PhotoSwipe), curtidas, comentários, legenda, download autorizado, pedido de remoção | ✅ pronto |
| Retrospectivas/Wrapped, conquistas automáticas, estatísticas, PWA instalável | 🔜 próximas etapas |

Nada é simulado: as telas mostram dados reais do seu banco. Sem banco configurado, o app avisa e não finge funcionar.

---

## Link do app

**https://farra-omega.vercel.app** — publicado pela Vercel a partir do GitHub (`rafaelcesbraga-netizen/FARRA`).
Cada atualização enviada ao GitHub vai para o ar sozinha em ~2 minutos.

## Atualizações do banco
Quando uma etapa nova mexer no banco, rode no Supabase (SQL Editor) o arquivo `supabase/atualizar_*.sql`
indicado. Esses arquivos podem ser rodados mais de uma vez sem problema.

## Como colocar para rodar no computador (opcional)

### 1. Instale o Node.js
Baixe a versão **LTS** em https://nodejs.org e instale (próximo, próximo, concluir).
Para conferir, abra o **Prompt de Comando** e digite `node -v`. Tem que aparecer v20 ou maior.

### 2. Crie o projeto no Supabase (grátis)
1. Entre em https://supabase.com e crie uma conta.
2. Clique em **New project**. Nome: `farra`. Região: **South America (São Paulo)**. Guarde a senha do banco.
3. Espere uns 2 minutos até o projeto ficar pronto.

### 3. Crie o banco de dados
1. No menu do Supabase, abra **SQL Editor** > **New query**.
2. Abra o arquivo `supabase/instalar_tudo.sql` (no Bloco de Notas), copie tudo e cole lá.
3. Clique em **Run**. Deve aparecer "Success". Rode **só uma vez**.

> **Já rodou o `instalar_tudo.sql` antes?** Não rode de novo (vai dar erro de "already exists").
> Rode só as migrações novas da pasta `supabase/migrations/`, na ordem. Etapa 2 trouxe a
> `..._05_group_ownership.sql`; etapa 3 trouxe a `..._06_event_help.sql` e a `..._07_ranking_by_event_date.sql`.
> Se o login entra e volta com aviso de acesso, rode `supabase/liberar_acesso.sql` (projetos novos do Supabase
> não liberam as tabelas sozinhos). Se avisar que o perfil não existe, rode `supabase/corrigir_perfis.sql`.
> Os dois podem ser rodados quantas vezes quiser.
> Horário de término da farra (encerra sozinha): rode `supabase/atualizar_horario_fim.sql` (pode repetir).
> Novas atividades (Dar PT, Final feliz, Fechar a festa, Perder celular/chave/carteira): rode `supabase/atualizar_atividades.sql` (pode repetir).
> Beijar alguém +30: rode `supabase/atualizar_pontos_beijo.sql` (pode repetir).
> Localização ao vivo no pedido de ajuda: rode `supabase/atualizar_localizacao.sql` (pode repetir).
> Vídeos curtos no álbum (até 15 s / 30 MB): rode `supabase/atualizar_videos.sql` (pode repetir).
> Notificações no celular: rode `supabase/atualizar_push.sql` e copie a senha que aparece no fim.
> Na Vercel (Settings → Environment Variables) crie `PUSH_SECRET` (essa senha) e `VAPID_PRIVATE_KEY`
> (a chave privada que o Claude passou; a pública está em `src/lib/push.ts`) e faça um Redeploy.
> No iPhone, as notificações só funcionam com o FARRA adicionado à Tela de Início.
> Shot (+15), Bebida (+5), desafios surpresa, ponto em dobro e "1 confirma, 2 negam": rode `supabase/atualizar_surpresas.sql` (pode repetir).
> "Beijar nave" (+60, no lugar de Momento especial) e "Ficar de casal" (−30): rode `supabase/atualizar_beijar_nave.sql` (pode repetir).
> Chegar em alguém com resultado (Beijou, Tomou fora, Beijou nave) e Denúncia: rode `supabase/atualizar_chegada_denuncia.sql` (pode repetir). Se rodar de novo a `atualizar_surpresas.sql`, rode esta depois.

### 4. Ligue o app ao Supabase
1. No Supabase, clique em **Connect** (no topo) ou vá em **Project Settings > API Keys**.
2. Copie a **Project URL** e a **Publishable key** (começa com `sb_publishable_`).
3. Na pasta FARRA, copie o arquivo `.env.example` e renomeie a cópia para `.env.local`.
4. Abra o `.env.local` no Bloco de Notas e cole os dois valores:
   ```
   NEXT_PUBLIC_SUPABASE_URL=https://xxxxxxxx.supabase.co
   NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxxxxxx
   NEXT_PUBLIC_SITE_URL=http://localhost:3000
   ```
   ⚠️ Nunca coloque a **secret key / service_role** aqui. O FARRA não precisa dela.

### 5. Configure os links de e-mail
No Supabase: **Authentication > URL Configuration**
- **Site URL:** `http://localhost:3000`
- **Redirect URLs:** adicione `http://localhost:3000/**`

(Quando o app for publicado, adicione também o endereço definitivo, ex.: `https://farra.vercel.app/**`.)

> O e-mail grátis do Supabase manda poucas mensagens por hora. Para os amigos usarem de verdade,
> configure um SMTP próprio em **Authentication > Emails > SMTP** (ex.: Resend, que tem plano grátis).

### 6. (Opcional) Login com Google
**Authentication > Sign In / Providers > Google**: ative e cole o Client ID e o Secret criados no
Google Cloud Console (o próprio Supabase mostra o passo a passo e a URL de retorno). Sem isso, o
botão "Continuar com Google" avisa que ainda não foi ativado.

### 7. Rode o app
Abra o Prompt de Comando **dentro da pasta FARRA** (na barra de endereço do Explorador, digite `cmd` e Enter) e rode:
```
npm install
npm run dev
```
Abra http://localhost:3000 no navegador. Pronto! Crie sua conta, confirme o e-mail e entre.

---

## Comandos úteis

| Comando | Para quê |
|---|---|
| `npm run dev` | roda o app no seu computador |
| `npm run build` | confere se tudo compila para publicação |
| `npm test` | testes automáticos (validações, mensagens) |
| `npm run lint` | confere o código |

Os testes das regras do banco (pontos, confirmações, permissões entre grupos) ficam em
`supabase/tests/`. Eles rodam num PostgreSQL de teste (não no Supabase de verdade):
```
psql -d banco_teste -f supabase/tests/00_supabase_stub.sql -f supabase/instalar_tudo.sql -f supabase/tests/01_regras_principais.sql -f supabase/tests/02_grupos.sql -f supabase/tests/03_farras.sql -f supabase/tests/04_fotos.sql
```

---

## Como o banco funciona (resumo técnico)

- **Pontos nunca são gravados pelo app.** O celular chama funções do servidor (`log_activity`,
  `confirm_activity`, `undo_activity`) que validam tudo e lançam os pontos na tabela
  `score_transactions` (um livro-razão). Ranking = soma dessas transações.
- **Regras congeladas por farra:** ao criar uma farra, as regras do grupo são copiadas para
  `event_rules`. Mudar a regra do grupo depois não altera farras antigas.
- **Multiplicador 10x** por padrão (Beijo +5 → +50 pontos).
- **Momento especial** só pontua depois que um amigo presente confirma. Ninguém confirma o próprio.
- **Desfazer** não apaga histórico: lança um estorno. Correções de admin ficam em `audit_logs`.
- **Registros offline** usam um `client_id` único: reenviar não duplica.
- **Drinks, shots e passar mal** valem 0 pontos e são privados (só a própria pessoa vê).
- **Idade mínima: 18 anos**, verificada no cadastro e no banco.
- **RLS em todas as tabelas:** quem não é do grupo não vê nada do grupo; sem login não se vê nada.
- **Fotos das farras** ficam num bucket privado (`event-photos`), acessadas por URL temporária.
  Fotos de perfil e de grupo ficam em buckets de leitura pública com nomes aleatórios.

Estrutura:
```
src/app/(auth)      telas de entrar, criar conta, senha
src/app/(app)       telas com a barra inferior (início, grupos, ranking, perfil...)
src/app/auth        retorno dos links de e-mail e do Google; sair
src/lib             conexão com Supabase, validações, mensagens
supabase/migrations banco de dados (rodar em ordem) — instalar_tudo.sql junta as 4
```

## Próximas etapas
9. Estatísticas e Wrapped ·
10. Conquistas · 11. Acabamento e animações (AutoAnimate) · 12. PWA instalável e modo offline ·
13. Testes finais e publicação (Vercel).
