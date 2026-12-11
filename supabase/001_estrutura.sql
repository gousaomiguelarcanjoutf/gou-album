-- =========================================================
-- GOU São Miguel Arcanjo · Álbum de figurinhas
-- 001: estrutura e login
-- =========================================================
create extension if not exists pgcrypto with schema extensions;

-- ---------- Grupo ----------
create table config_grupo (
  id int primary key default 1 check (id = 1),
  codigo_grupo_hash text not null,
  pin_nucleo_hash   text not null
);

-- ---------- Temporadas e álbum ----------
create table temporadas (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  ordem int not null unique,
  status text not null default 'rascunho'
    check (status in ('rascunho','atual','anterior','encerrada')),
  -- visual próprio de cada temporada
  estilo_album     text,
  estilo_figurinha text,
  fundo_figurinha  text,
  verso_figurinha  text,
  cor_destaque     text,
  -- regras da temporada
  chance_dourada   numeric not null default 0.05 check (chance_dourada between 0 and 1),
  chance_historica numeric not null default 0.10 check (chance_historica between 0 and 1),
  figs_por_pacote  int not null default 3 check (figs_por_pacote between 1 and 10),
  limite_pacotes_dia int not null default 2 check (limite_pacotes_dia >= 0),
  dourada_so_por_dourada boolean not null default false,
  validade_troca_dias int not null default 3 check (validade_troca_dias between 1 and 30),
  criada_em timestamptz not null default now()
);
create unique index uma_temporada_atual on temporadas ((true)) where status = 'atual';

create table paginas (
  id uuid primary key default gen_random_uuid(),
  temporada_id uuid not null references temporadas on delete restrict,
  ordem int not null,
  titulo text not null,
  nota text,
  unique (temporada_id, ordem)
);

create table figurinhas (
  id uuid primary key default gen_random_uuid(),   -- código fixo
  temporada_id uuid not null references temporadas on delete restrict,
  pagina_id uuid references paginas on delete set null,
  numero int not null,
  posicao int not null default 0,
  formato text not null default 'em_pe' check (formato in ('em_pe','deitada')),
  tipo text not null default 'normal' check (tipo in ('normal','dourada','prateada')),
  nome text,                                       -- vazio = espaço reservado
  sigla text,
  imagem_url text,
  foto_autorizada boolean not null default false,
  arquivada boolean not null default false,
  unique (temporada_id, numero),
  check (nome is null or foto_autorizada)
);

-- ---------- Pessoas ----------
create table membros (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  pin_hash text,
  nucleo boolean not null default false,
  tentativas int not null default 0,
  bloqueado_ate timestamptz,
  criado_em timestamptz not null default now()
);
create unique index membros_nome_unico on membros (lower(trim(nome)));

create table sessoes (
  token_hash text primary key,
  membro_id uuid not null references membros on delete cascade,
  criada_em timestamptz not null default now(),
  expira_em timestamptz not null
);

-- ---------- Progresso ----------
create table pacotinhos (
  id uuid primary key default gen_random_uuid(),
  membro_id uuid not null references membros on delete cascade,
  origem text not null check (origem in ('encontro','desafio','quiz','nucleo')),
  conta_limite boolean not null default true,
  ganho_em timestamptz not null default now(),
  aberto_em timestamptz
);

create table minhas_figurinhas (
  id uuid primary key default gen_random_uuid(),
  membro_id uuid not null references membros on delete cascade,
  figurinha_id uuid not null references figurinhas on delete restrict,
  situacao text not null default 'na_mao' check (situacao in ('na_mao','colada','reservada')),
  origem text not null check (origem in ('pacotinho','troca','nucleo')),
  pacotinho_id uuid references pacotinhos on delete set null,
  obtida_em timestamptz not null default now()
);
create unique index uma_colada_por_figurinha
  on minhas_figurinhas (membro_id, figurinha_id) where situacao = 'colada';
create index minhas_figurinhas_membro on minhas_figurinhas (membro_id);

-- ---------- Encontros e formas de ganhar ----------
create table agenda (
  id int primary key default 1 check (id = 1),
  dia_semana int not null default 2 check (dia_semana between 0 and 6),
  horario time not null default '17:40',
  local text not null default 'UTFPR-CP',
  especial_data date,
  especial_horario time,
  especial_local text
);
insert into agenda default values;

create table regras_semana (
  semana_inicio date primary key,
  pacotes_presenca int not null default 2 check (pacotes_presenca between 0 and 2),
  desafio_ativo boolean not null default false,
  desafio_texto text,
  desafio_vale_pacote boolean not null default true,
  atualizado_em timestamptz not null default now(),
  check (not desafio_ativo or desafio_texto is not null)
);

create table quizzes (
  id uuid primary key default gen_random_uuid(),
  dia date not null unique,
  pergunta text not null,
  respostas jsonb not null,
  correta int not null,
  vale_pacote boolean not null default true
);

create table respostas_quiz (
  quiz_id uuid not null references quizzes on delete cascade,
  membro_id uuid not null references membros on delete cascade,
  acertou boolean not null,
  respondido_em timestamptz not null default now(),
  primary key (quiz_id, membro_id)
);

create table desafios_cumpridos (
  semana_inicio date not null references regras_semana on delete cascade,
  membro_id uuid not null references membros on delete cascade,
  cumprido_em timestamptz not null default now(),
  primary key (semana_inicio, membro_id)
);

create table encontros (
  id uuid primary key default gen_random_uuid(),
  codigo_hash text not null,
  pacotes int not null check (pacotes between 0 and 2),
  aberto_em timestamptz not null default now(),
  fechado_em timestamptz
);
create unique index um_encontro_aberto on encontros ((true)) where fechado_em is null;

create table presencas (
  encontro_id uuid not null references encontros on delete cascade,
  membro_id uuid not null references membros on delete cascade,
  lido_em timestamptz not null default now(),
  primary key (encontro_id, membro_id)
);

-- ---------- Trocas ----------
create table trocas (
  id uuid primary key default gen_random_uuid(),
  de_membro uuid references membros on delete set null,
  para_membro uuid references membros on delete set null,
  oferecida uuid references minhas_figurinhas on delete set null,
  pedida_figurinha uuid not null references figurinhas on delete restrict,
  status text not null default 'pendente'
    check (status in ('pendente','aceita','recusada','expirada','cancelada')),
  criada_em timestamptz not null default now(),
  expira_em timestamptz not null,
  resolvida_em timestamptz
);

-- ---------- Segurança: ninguém lê as tabelas direto ----------
do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- =========================================================
-- Login
-- =========================================================
create or replace function membro_da_sessao(p_token text)
returns uuid language plpgsql security definer
set search_path = public, extensions as $$
declare v uuid;
begin
  select membro_id into v from sessoes
   where token_hash = encode(digest(p_token, 'sha256'), 'hex') and expira_em > now();
  if v is null then raise exception 'sessao_invalida'; end if;
  return v;
end $$;

create or replace function entrar(p_nome text, p_pin text, p_codigo text default null, p_novo boolean default false)
returns json language plpgsql security definer
set search_path = public, extensions as $$
declare m membros; t text; nome_limpo text := trim(p_nome);
begin
  if nome_limpo = '' then return json_build_object('erro','Digite seu nome'); end if;
  if p_pin !~ '^\d{4}$' then return json_build_object('erro','O PIN precisa ter 4 números'); end if;
  select * into m from membros where lower(trim(nome)) = lower(nome_limpo);
  if p_novo then
    if p_codigo is null or not exists (
      select 1 from config_grupo where codigo_grupo_hash = crypt(p_codigo, codigo_grupo_hash)) then
      return json_build_object('erro','Código do grupo incorreto');
    end if;
    if found then
      return json_build_object('erro','nome_em_uso',
        'mensagem','Já tem alguém com esse nome. Coloque um sobrenome ou apelido.');
    end if;
    insert into membros (nome, pin_hash) values (nome_limpo, crypt(p_pin, gen_salt('bf')))
    returning * into m;
  else
    if not found then return json_build_object('erro','Nome ou PIN incorreto'); end if;
    if m.bloqueado_ate > now() then
      return json_build_object('erro','Muitas tentativas. Tente de novo em 15 minutos.');
    end if;
    if m.pin_hash is null then
      update membros set pin_hash = crypt(p_pin, gen_salt('bf')), tentativas = 0 where id = m.id;
    elsif m.pin_hash <> crypt(p_pin, m.pin_hash) then
      update membros set tentativas = tentativas + 1,
        bloqueado_ate = case when tentativas + 1 >= 5 then now() + interval '15 minutes' end
       where id = m.id;
      return json_build_object('erro','Nome ou PIN incorreto');
    else
      update membros set tentativas = 0, bloqueado_ate = null where id = m.id;
    end if;
  end if;
  t := encode(gen_random_bytes(32), 'hex');
  insert into sessoes (token_hash, membro_id, expira_em)
  values (encode(digest(t, 'sha256'), 'hex'), m.id, now() + interval '180 days');
  return json_build_object('token', t, 'nome', m.nome, 'nucleo', m.nucleo);
end $$;

create or replace function sair(p_token text)
returns void language sql security definer
set search_path = public, extensions as $$
  delete from sessoes where token_hash = encode(digest(p_token, 'sha256'), 'hex');
$$;

create or replace function apagar_minha_conta(p_token text, p_pin text)
returns json language plpgsql security definer
set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  if not exists (select 1 from membros where id = v and pin_hash = crypt(p_pin, pin_hash)) then
    return json_build_object('erro','PIN incorreto');
  end if;
  update minhas_figurinhas set situacao = 'na_mao'
   where situacao = 'reservada' and id in (select oferecida from trocas where status = 'pendente' and para_membro = v);
  update trocas set status = 'cancelada', resolvida_em = now()
   where status = 'pendente' and (de_membro = v or para_membro = v);
  delete from membros where id = v;
  return json_build_object('ok', true);
end $$;

-- Usado pelo despertador do GitHub
create or replace function ping() returns text language sql as $$ select 'ok' $$;

revoke execute on function membro_da_sessao(text) from public, anon, authenticated;
