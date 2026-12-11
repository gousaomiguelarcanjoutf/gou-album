# GOU São Miguel Arcanjo · Álbum de figurinhas

App gratuito de álbum de figurinhas do GOU São Miguel Arcanjo (UTFPR-CP).

## Estrutura
- `index.html`: o app (opção 2). Ainda protótipo: não está ligado ao Supabase.
- `prototipos/`: testes do pacotinho e da figurinha holográfica.
- `supabase/`: código do banco. Rodar no SQL Editor nesta ordem: 001, 002, 003.
- `.github/workflows/manter-acordado.yml`: acessa o Supabase uma vez por dia para ele não pausar.
- `docs/CONTEXTO.md`: tudo que já foi decidido. Colar no Claude ao retomar o projeto.

## Segredos (NUNCA colocar no GitHub)
- Código do grupo e PIN do núcleo: configurados direto no Supabase.
- Chave `service_role`/secret do Supabase.
- Os secrets `SUPABASE_URL` e `SUPABASE_ANON_KEY` ficam em Settings → Secrets and variables → Actions.

## Publicação
A Vercel está ligada a este repositório: cada alteração salva na branch `main` é publicada sozinha.