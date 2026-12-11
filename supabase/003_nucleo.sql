-- =========================================================
-- 003: funções da área do núcleo
-- =========================================================

-- Entrar na área do núcleo (5 erros = trava 15 minutos)
create or replace function nucleo_entrar(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); m membros;
begin
  select * into m from membros where id = v for update;
  if m.bloqueado_ate > now() then return json_build_object('erro','Muitas tentativas. Tente de novo em 15 minutos.'); end if;
  if not exists (select 1 from config_grupo where pin_nucleo_hash = crypt(p_pin, pin_nucleo_hash)) then
    update membros set tentativas = tentativas + 1,
      bloqueado_ate = case when tentativas + 1 >= 5 then now() + interval '15 minutes' end where id = v;
    return json_build_object('erro','PIN do núcleo incorreto');
  end if;
  update membros set nucleo = true, tentativas = 0, bloqueado_ate = null where id = v;
  return json_build_object('ok', true);
end $$;

-- Confere núcleo em toda ação (uso interno)
create or replace function nucleo(p_token text, p_pin text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  if not exists (select 1 from membros where id = v and nucleo)
     or not exists (select 1 from config_grupo where pin_nucleo_hash = crypt(p_pin, pin_nucleo_hash)) then
    raise exception 'acesso_nucleo_negado';
  end if;
  return v;
end $$;
revoke execute on function nucleo(text, text) from public, anon, authenticated;

-- ---------- Encontro ----------
create or replace function nucleo_agenda_padrao(p_token text, p_pin text, p_dia int, p_horario time, p_local text)
returns json language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if coalesce(trim(p_local), '') = '' then return json_build_object('erro','Escreva o local'); end if;
  update agenda set dia_semana = p_dia, horario = p_horario, local = trim(p_local),
                    especial_data = null, especial_horario = null, especial_local = null where id = 1;
  return json_build_object('ok', true);
end $$;

-- "Só o próximo". Mandar p_data = null volta ao padrão semanal.
create or replace function nucleo_agenda_especial(p_token text, p_pin text, p_data date, p_horario time default null, p_local text default null)
returns json language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if p_data is not null and (p_horario is null or coalesce(trim(p_local), '') = '') then
    return json_build_object('erro','Preencha horário e local');
  end if;
  update agenda set especial_data = p_data, especial_horario = p_horario, especial_local = nullif(trim(p_local), '') where id = 1;
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_abrir_encontro(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare cod text := encode(gen_random_bytes(12), 'hex'); r regras_semana;
begin
  perform nucleo(p_token, p_pin);
  r := regras_atuais();
  update encontros set fechado_em = now() where fechado_em is null;
  insert into encontros (codigo_hash, pacotes) values (crypt(cod, gen_salt('bf')), r.pacotes_presenca);
  return json_build_object('codigo', cod, 'pacotes', r.pacotes_presenca);   -- o app transforma em QR
end $$;

create or replace function nucleo_fechar_encontro(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update encontros set fechado_em = now() where fechado_em is null;
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_presencas(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  return json_build_object('aberto', exists (select 1 from encontros where fechado_em is null),
    'presencas', (select count(*) from presencas p join encontros e on e.id = p.encontro_id where e.fechado_em is null));
end $$;

-- ---------- Semana ----------
create or replace function nucleo_semana(p_token text, p_pin text, p_pacotes int,
  p_desafio_ativo boolean, p_desafio_texto text, p_desafio_vale boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if p_desafio_ativo and coalesce(trim(p_desafio_texto), '') = '' then
    return json_build_object('erro','Escreva o desafio ou desligue ele');
  end if;
  perform regras_atuais();
  update regras_semana set pacotes_presenca = p_pacotes, desafio_ativo = p_desafio_ativo,
    desafio_texto = nullif(trim(p_desafio_texto), ''), desafio_vale_pacote = p_desafio_vale, atualizado_em = now()
   where semana_inicio = semana_atual();
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_quiz(p_token text, p_pin text, p_dia date, p_pergunta text,
  p_respostas jsonb, p_correta int, p_vale boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if coalesce(trim(p_pergunta), '') = '' or jsonb_array_length(p_respostas) < 2
     or p_correta < 0 or p_correta >= jsonb_array_length(p_respostas) then
    return json_build_object('erro','Preencha a pergunta, pelo menos duas respostas e marque a certa');
  end if;
  insert into quizzes (dia, pergunta, respostas, correta, vale_pacote)
  values (p_dia, trim(p_pergunta), p_respostas, p_correta, p_vale)
  on conflict (dia) do update set pergunta = excluded.pergunta, respostas = excluded.respostas,
    correta = excluded.correta, vale_pacote = excluded.vale_pacote;
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_quiz_remover(p_token text, p_pin text, p_dia date) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  delete from quizzes where dia = p_dia;
  return json_build_object('ok', true);
end $$;

-- ---------- Temporadas, páginas e figurinhas ----------
-- p_dados é um objeto com os campos a mudar, por exemplo {"nome":"Temporada 2","chance_dourada":0.04}
create or replace function nucleo_temporada(p_token text, p_pin text, p_id uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r temporadas;
begin
  perform nucleo(p_token, p_pin);
  if p_id is null then
    insert into temporadas (nome, ordem)
    values (coalesce(p_dados->>'nome', 'Nova temporada'),
            coalesce((p_dados->>'ordem')::int, (select coalesce(max(ordem), 0) + 1 from temporadas)))
    returning * into r;
  else
    select * into r from temporadas where id = p_id for update;
    if not found then return json_build_object('erro','Temporada não encontrada'); end if;
  end if;
  r := jsonb_populate_record(r, p_dados - 'id' - 'status' - 'criada_em');
  update temporadas set nome = r.nome, ordem = r.ordem, estilo_album = r.estilo_album,
    estilo_figurinha = r.estilo_figurinha, fundo_figurinha = r.fundo_figurinha, verso_figurinha = r.verso_figurinha,
    cor_destaque = r.cor_destaque, chance_dourada = r.chance_dourada, chance_historica = r.chance_historica,
    figs_por_pacote = r.figs_por_pacote, limite_pacotes_dia = r.limite_pacotes_dia,
    dourada_so_por_dourada = r.dourada_so_por_dourada, validade_troca_dias = r.validade_troca_dias
   where id = r.id;
  return json_build_object('ok', true, 'id', r.id);
end $$;

-- Mudar a situação. Ao virar "atual", a atual de antes vira "anterior".
create or replace function nucleo_status_temporada(p_token text, p_pin text, p_id uuid, p_status text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if p_status not in ('rascunho','atual','anterior','encerrada') then return json_build_object('erro','Situação inválida'); end if;
  if p_status = 'atual' then update temporadas set status = 'anterior' where status = 'atual' and id <> p_id; end if;
  update temporadas set status = p_status where id = p_id;
  if p_status = 'encerrada' then
    update minhas_figurinhas set situacao = 'na_mao' where situacao = 'reservada' and id in (
      select tr.oferecida from trocas tr join minhas_figurinhas m on m.id = tr.oferecida
      join figurinhas f on f.id = m.figurinha_id where tr.status = 'pendente' and f.temporada_id = p_id);
    update trocas set status = 'cancelada', resolvida_em = now() where status = 'pendente' and (
      pedida_figurinha in (select id from figurinhas where temporada_id = p_id)
      or oferecida in (select m.id from minhas_figurinhas m join figurinhas f on f.id = m.figurinha_id where f.temporada_id = p_id));
  end if;
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_pagina(p_token text, p_pin text, p_id uuid, p_temporada uuid,
  p_ordem int, p_titulo text, p_nota text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare novo uuid;
begin
  perform nucleo(p_token, p_pin);
  if coalesce(trim(p_titulo), '') = '' then return json_build_object('erro','Escreva o título da página'); end if;
  if p_id is null then
    insert into paginas (temporada_id, ordem, titulo, nota) values (p_temporada, p_ordem, trim(p_titulo), nullif(trim(p_nota), ''))
    returning id into novo;
  else
    update paginas set ordem = p_ordem, titulo = trim(p_titulo), nota = nullif(trim(p_nota), '') where id = p_id;
    novo := p_id;
  end if;
  return json_build_object('ok', true, 'id', novo);
end $$;

-- Criar ou editar figurinha (ou espaço reservado). Nome vazio = espaço reservado.
create or replace function nucleo_figurinha(p_token text, p_pin text, p_id uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r figurinhas; nome_limpo text := nullif(trim(p_dados->>'nome'), '');
begin
  perform nucleo(p_token, p_pin);
  if nome_limpo is not null and not coalesce((p_dados->>'foto_autorizada')::boolean, false) then
    return json_build_object('erro','Confirme a autorização antes de salvar');
  end if;
  if p_id is null then
    if p_dados->>'temporada_id' is null or p_dados->>'numero' is null then
      return json_build_object('erro','Informe a temporada e o número');
    end if;
    insert into figurinhas (temporada_id, numero) values ((p_dados->>'temporada_id')::uuid, (p_dados->>'numero')::int)
    returning * into r;
  else
    select * into r from figurinhas where id = p_id for update;
    if not found then return json_build_object('erro','Figurinha não encontrada'); end if;
  end if;
  r := jsonb_populate_record(r, (p_dados - 'id' - 'arquivada') || jsonb_build_object('nome', nome_limpo));
  update figurinhas set temporada_id = r.temporada_id, pagina_id = r.pagina_id, numero = r.numero,
    posicao = r.posicao, formato = r.formato, tipo = r.tipo, nome = r.nome, sigla = r.sigla,
    imagem_url = r.imagem_url, foto_autorizada = r.foto_autorizada
   where id = r.id;
  return json_build_object('ok', true, 'id', r.id, 'reservado', r.nome is null);
end $$;

create or replace function nucleo_arquivar(p_token text, p_pin text, p_id uuid, p_arquivar boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update figurinhas set arquivada = p_arquivar where id = p_id;
  return json_build_object('ok', true);
end $$;

-- Lista completa de uma temporada (com nomes) para a área do núcleo
create or replace function nucleo_listar(p_token text, p_pin text, p_temporada uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  return json_build_object(
    'temporada', (select row_to_json(t) from temporadas t where t.id = p_temporada),
    'paginas', (select coalesce(json_agg(row_to_json(p) order by p.ordem), '[]') from paginas p where p.temporada_id = p_temporada),
    'figurinhas', (select coalesce(json_agg(row_to_json(f) order by f.numero), '[]') from figurinhas f where f.temporada_id = p_temporada),
    'temporadas', (select coalesce(json_agg(json_build_object('id', id, 'nome', nome, 'status', status) order by ordem), '[]') from temporadas));
end $$;

-- ---------- Membros ----------
create or replace function nucleo_membros(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  return (select coalesce(json_agg(json_build_object('id', m.id, 'nome', m.nome, 'nucleo', m.nucleo,
      'criado_em', m.criado_em, 'pin_resetado', m.pin_hash is null,
      'coladas', (select count(*) from minhas_figurinhas x where x.membro_id = m.id and x.situacao = 'colada'))
      order by lower(m.nome)), '[]') from membros m);
end $$;

create or replace function nucleo_resetar_pin(p_token text, p_pin text, p_membro uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update membros set pin_hash = null, tentativas = 0, bloqueado_ate = null where id = p_membro;
  delete from sessoes where membro_id = p_membro;
  return json_build_object('ok', true);
end $$;

-- +1 pacotinho (não conta no limite do dia)
create or replace function nucleo_dar_pacotinho(p_token text, p_pin text, p_membro uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  insert into pacotinhos (membro_id, origem, conta_limite) values (p_membro, 'nucleo', false);
  return json_build_object('ok', true);
end $$;

create or replace function nucleo_definir_nucleo(p_token text, p_pin text, p_membro uuid, p_nucleo boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update membros set nucleo = p_nucleo where id = p_membro;
  return json_build_object('ok', true);
end $$;

-- Trocar código do grupo e/ou PIN do núcleo (mande null no que não for mudar)
create or replace function nucleo_trocar_segredos(p_token text, p_pin text, p_novo_codigo text, p_novo_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if p_novo_pin is not null and p_novo_pin !~ '^\d{4}$' then return json_build_object('erro','O PIN precisa ter 4 números'); end if;
  update config_grupo set
    codigo_grupo_hash = case when p_novo_codigo is null then codigo_grupo_hash else crypt(p_novo_codigo, gen_salt('bf')) end,
    pin_nucleo_hash   = case when p_novo_pin   is null then pin_nucleo_hash   else crypt(p_novo_pin,   gen_salt('bf')) end
   where id = 1;
  return json_build_object('ok', true);
end $$;

-- ---------- Backup (sem PINs e sem sessões) ----------
create or replace function nucleo_backup(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  return json_build_object(
    'gerado_em', now(),
    'temporadas', (select coalesce(json_agg(x), '[]') from temporadas x),
    'paginas', (select coalesce(json_agg(x), '[]') from paginas x),
    'figurinhas', (select coalesce(json_agg(x), '[]') from figurinhas x),
    'membros', (select coalesce(json_agg(json_build_object('id', id, 'nome', nome, 'nucleo', nucleo, 'criado_em', criado_em)), '[]') from membros),
    'minhas_figurinhas', (select coalesce(json_agg(x), '[]') from minhas_figurinhas x),
    'pacotinhos', (select coalesce(json_agg(x), '[]') from pacotinhos x),
    'agenda', (select row_to_json(x) from agenda x where id = 1),
    'regras_semana', (select coalesce(json_agg(x), '[]') from regras_semana x),
    'quizzes', (select coalesce(json_agg(x), '[]') from quizzes x),
    'respostas_quiz', (select coalesce(json_agg(x), '[]') from respostas_quiz x),
    'desafios_cumpridos', (select coalesce(json_agg(x), '[]') from desafios_cumpridos x),
    'encontros', (select coalesce(json_agg(json_build_object('id', id, 'pacotes', pacotes, 'aberto_em', aberto_em, 'fechado_em', fechado_em)), '[]') from encontros),
    'presencas', (select coalesce(json_agg(x), '[]') from presencas x),
    'trocas', (select coalesce(json_agg(x), '[]') from trocas x));
end $$;