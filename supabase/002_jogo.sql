-- =========================================================
-- 002: regras do jogo (rodam no servidor)
-- =========================================================

-- ---------- Ajudantes internos ----------
create or replace function hoje_br() returns date language sql stable as
$$ select (now() at time zone 'America/Sao_Paulo')::date $$;

create or replace function semana_atual() returns date language sql stable as
$$ select date_trunc('week', hoje_br())::date $$;   -- segunda-feira

create or replace function temporada_atual() returns temporadas
language sql stable security definer set search_path = public as
$$ select * from temporadas where status = 'atual' limit 1 $$;

-- Regras da semana: se não existir, copia da semana anterior (desafio começa desligado)
create or replace function regras_atuais() returns regras_semana
language plpgsql security definer set search_path = public as $$
declare r regras_semana; ant regras_semana;
begin
  select * into r from regras_semana where semana_inicio = semana_atual();
  if found then return r; end if;
  select * into ant from regras_semana order by semana_inicio desc limit 1;
  insert into regras_semana (semana_inicio, pacotes_presenca, desafio_vale_pacote)
  values (semana_atual(), coalesce(ant.pacotes_presenca, 2), coalesce(ant.desafio_vale_pacote, true))
  on conflict (semana_inicio) do nothing;
  select * into r from regras_semana where semana_inicio = semana_atual();
  return r;
end $$;

-- Dá pacotinhos respeitando o limite do dia. Devolve quantos deu.
create or replace function dar_pacotes(p_membro uuid, p_qtd int, p_origem text)
returns int language plpgsql security definer set search_path = public as $$
declare lim int; ja int; pode int;
begin
  if p_qtd <= 0 then return 0; end if;
  select coalesce((select limite_pacotes_dia from temporadas where status = 'atual'), 2) into lim;
  perform 1 from membros where id = p_membro for update;
  select count(*) into ja from pacotinhos
   where membro_id = p_membro and conta_limite
     and (ganho_em at time zone 'America/Sao_Paulo')::date = hoje_br();
  pode := greatest(0, least(p_qtd, lim - ja));
  insert into pacotinhos (membro_id, origem) select p_membro, p_origem from generate_series(1, pode);
  return pode;
end $$;

-- Um exemplar é "repetido" se a pessoa já tem aquela figurinha colada ou um exemplar mais antigo
create or replace function e_repetida(p_ex uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from minhas_figurinhas e
    join minhas_figurinhas o on o.membro_id = e.membro_id and o.figurinha_id = e.figurinha_id and o.id <> e.id
    where e.id = p_ex and e.situacao in ('na_mao','reservada')
      and (o.situacao = 'colada' or o.obtida_em < e.obtida_em or (o.obtida_em = e.obtida_em and o.id < e.id)))
$$;

-- Dados completos de uma figurinha + visual da temporada dela
create or replace function fig_json(p_fig uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('id', f.id, 'numero', f.numero, 'nome', f.nome, 'sigla', f.sigla,
    'tipo', f.tipo, 'formato', f.formato, 'imagem', f.imagem_url, 'pagina_id', f.pagina_id,
    'posicao', f.posicao, 'temporada_id', t.id, 'temporada', t.nome, 'historica', t.status <> 'atual',
    'estilo', t.estilo_figurinha, 'fundo', t.fundo_figurinha, 'verso', t.verso_figurinha)
  from figurinhas f join temporadas t on t.id = f.temporada_id where f.id = p_fig
$$;

-- Devolve repetidas reservadas de propostas vencidas
create or replace function expirar_trocas() returns void
language plpgsql security definer set search_path = public as $$
begin
  update minhas_figurinhas set situacao = 'na_mao'
   where situacao = 'reservada'
     and id in (select oferecida from trocas where status = 'pendente' and expira_em < now());
  update trocas set status = 'expirada', resolvida_em = now()
   where status = 'pendente' and expira_em < now();
end $$;

-- ---------- O que o app chama ----------

-- Tela inicial: tudo que a pessoa precisa ver
create or replace function estado(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); r regras_semana; a agenda; q quizzes; t temporadas;
begin
  perform expirar_trocas();
  r := regras_atuais(); t := temporada_atual();
  select * into a from agenda where id = 1;
  select * into q from quizzes where dia = hoje_br();
  return json_build_object(
    'nome', (select nome from membros where id = v),
    'temporada', case when t.id is null then null else json_build_object(
        'id', t.id, 'nome', t.nome, 'limite_dia', t.limite_pacotes_dia,
        'total', (select count(*) from figurinhas where temporada_id = t.id and not arquivada),
        'coladas', (select count(*) from minhas_figurinhas m join figurinhas f on f.id = m.figurinha_id
                     where m.membro_id = v and m.situacao = 'colada' and f.temporada_id = t.id)) end,
    'pacotinhos_fechados', (select count(*) from pacotinhos where membro_id = v and aberto_em is null),
    'ganhos_hoje', (select count(*) from pacotinhos where membro_id = v and conta_limite
                    and (ganho_em at time zone 'America/Sao_Paulo')::date = hoje_br()),
    'proximo_encontro', case when a.especial_data is not null and a.especial_data >= hoje_br()
        then json_build_object('data', a.especial_data, 'horario', a.especial_horario, 'local', a.especial_local, 'especial', true)
        else json_build_object('dia_semana', a.dia_semana, 'horario', a.horario, 'local', a.local, 'especial', false) end,
    'semana', json_build_object('pacotes_presenca', r.pacotes_presenca,
        'desafio_ativo', r.desafio_ativo, 'desafio_texto', r.desafio_texto, 'desafio_vale', r.desafio_vale_pacote,
        'desafio_cumprido', exists (select 1 from desafios_cumpridos where semana_inicio = r.semana_inicio and membro_id = v)),
    'quiz', case when q.id is null then null else json_build_object('pergunta', q.pergunta, 'respostas', q.respostas,
        'vale', q.vale_pacote, 'respondido', exists (select 1 from respostas_quiz where quiz_id = q.id and membro_id = v)) end,
    'encontro_aberto', exists (select 1 from encontros where fechado_em is null),
    'mao', (select coalesce(json_agg(json_build_object('exemplar', m.id, 'situacao', m.situacao,
              'repetida', e_repetida(m.id), 'figurinha', fig_json(m.figurinha_id)) order by m.obtida_em), '[]')
            from minhas_figurinhas m where m.membro_id = v and m.situacao in ('na_mao','reservada'))
  );
end $$;

-- Estante: todas as temporadas com o progresso da pessoa
create or replace function estante(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  return (select coalesce(json_agg(json_build_object('id', t.id, 'nome', t.nome, 'status', t.status, 'ordem', t.ordem,
      'estilo_album', t.estilo_album, 'cor', t.cor_destaque,
      'total', (select count(*) from figurinhas f where f.temporada_id = t.id and not f.arquivada),
      'coladas', (select count(*) from minhas_figurinhas m join figurinhas f on f.id = m.figurinha_id
                   where m.membro_id = v and m.situacao = 'colada' and f.temporada_id = t.id)) order by t.ordem), '[]')
    from temporadas t);
end $$;

-- Álbum de uma temporada. Espaço vazio volta SÓ com número, tipo, formato e posição (surpresa).
create or replace function album(p_token text, p_temporada uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  if not exists (select 1 from temporadas where id = p_temporada and status in ('atual','anterior','encerrada')) then
    return json_build_object('erro','Álbum não encontrado');
  end if;
  return json_build_object(
    'temporada', (select json_build_object('id', t.id, 'nome', t.nome, 'status', t.status,
        'estilo_album', t.estilo_album, 'estilo_figurinha', t.estilo_figurinha, 'fundo', t.fundo_figurinha,
        'verso', t.verso_figurinha, 'cor', t.cor_destaque) from temporadas t where t.id = p_temporada),
    'paginas', (select coalesce(json_agg(json_build_object('id', p.id, 'ordem', p.ordem, 'titulo', p.titulo, 'nota', p.nota,
        'espacos', (select coalesce(jsonb_agg(
            case when exists (select 1 from minhas_figurinhas m where m.membro_id = v and m.figurinha_id = f.id and m.situacao = 'colada')
              then fig_json(f.id)::jsonb || jsonb_build_object('colada', true)
              else jsonb_build_object('id', f.id, 'numero', f.numero, 'tipo', f.tipo, 'formato', f.formato,
                                      'posicao', f.posicao, 'colada', false) end
            order by f.posicao), '[]'::jsonb)
          from figurinhas f where f.pagina_id = p.id and not f.arquivada)) order by p.ordem), '[]')
      from paginas p where p.temporada_id = p_temporada));
end $$;

-- Abrir o pacotinho mais antigo. O sorteio acontece aqui.
create or replace function abrir_pacotinho(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); t temporadas := temporada_atual();
        pk uuid; i int; f uuid; hist boolean; res jsonb := '[]'; ex uuid; rep boolean;
begin
  if t.id is null then return json_build_object('erro','Nenhuma temporada aberta'); end if;
  select id into pk from pacotinhos where membro_id = v and aberto_em is null
   order by ganho_em limit 1 for update skip locked;
  if pk is null then return json_build_object('erro','Você não tem pacotinhos'); end if;
  update pacotinhos set aberto_em = now() where id = pk;

  for i in 1..t.figs_por_pacote loop
    hist := random() < t.chance_historica and exists (
      select 1 from figurinhas fg join temporadas x on x.id = fg.temporada_id
       where x.status = 'anterior' and fg.nome is not null and not fg.arquivada);
    f := null;
    if random() < t.chance_dourada then
      select fg.id into f from figurinhas fg join temporadas x on x.id = fg.temporada_id
       where (case when hist then x.status = 'anterior' else x.id = t.id end)
         and fg.tipo = 'dourada' and fg.nome is not null and not fg.arquivada
       order by random() limit 1;
    end if;
    if f is null then
      select fg.id into f from figurinhas fg join temporadas x on x.id = fg.temporada_id
       where (case when hist then x.status = 'anterior' else x.id = t.id end)
         and fg.tipo <> 'dourada' and fg.nome is not null and not fg.arquivada
       order by random() limit 1;
    end if;
    if f is null and hist then   -- não achou histórica: pega da atual
      select fg.id into f from figurinhas fg
       where fg.temporada_id = t.id and fg.tipo <> 'dourada' and fg.nome is not null and not fg.arquivada
       order by random() limit 1;
    end if;
    continue when f is null;
    rep := exists (select 1 from minhas_figurinhas where membro_id = v and figurinha_id = f);
    insert into minhas_figurinhas (membro_id, figurinha_id, origem, pacotinho_id)
    values (v, f, 'pacotinho', pk) returning id into ex;
    res := res || jsonb_build_array(jsonb_build_object('exemplar', ex, 'repetida', rep, 'figurinha', fig_json(f)::jsonb));
  end loop;

  if jsonb_array_length(res) = 0 then
    raise exception 'Ainda não há figurinhas prontas nesta temporada';   -- desfaz a abertura
  end if;
  -- a dourada (especial) vem por último
  return json_build_object('figurinhas',
    (select jsonb_agg(x order by (x->'figurinha'->>'tipo') = 'dourada') from jsonb_array_elements(res) x));
end $$;

-- Colar no álbum
create or replace function colar(p_token text, p_exemplar uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); m minhas_figurinhas;
begin
  select * into m from minhas_figurinhas where id = p_exemplar and membro_id = v for update;
  if not found or m.situacao <> 'na_mao' then return json_build_object('erro','Essa figurinha não está na sua mão'); end if;
  if exists (select 1 from minhas_figurinhas where membro_id = v and figurinha_id = m.figurinha_id and situacao = 'colada') then
    return json_build_object('erro','Essa você já colou. Ofereça na troca');
  end if;
  if not exists (select 1 from figurinhas f join temporadas t on t.id = f.temporada_id
                  where f.id = m.figurinha_id and t.status in ('atual','anterior')) then
    return json_build_object('erro','Esse álbum está encerrado');
  end if;
  update minhas_figurinhas set situacao = 'colada' where id = p_exemplar;
  return json_build_object('ok', true);
end $$;

-- Ler o QR do encontro
create or replace function ler_qr(p_token text, p_codigo text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); e encontros; n int;
begin
  select * into e from encontros where fechado_em is null;
  if not found or e.codigo_hash <> crypt(p_codigo, e.codigo_hash) then
    return json_build_object('erro','Nenhum encontro aberto com esse código');
  end if;
  insert into presencas (encontro_id, membro_id) values (e.id, v) on conflict do nothing;
  if not found then return json_build_object('erro','Sua presença já foi confirmada neste encontro'); end if;
  n := dar_pacotes(v, e.pacotes, 'encontro');
  return json_build_object('ok', true, 'pacotinhos', n);
end $$;

-- Desafio da semana
create or replace function cumprir_desafio(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); r regras_semana; n int := 0;
begin
  r := regras_atuais();
  if not r.desafio_ativo then return json_build_object('erro','Não tem desafio nesta semana'); end if;
  insert into desafios_cumpridos (semana_inicio, membro_id) values (r.semana_inicio, v) on conflict do nothing;
  if not found then return json_build_object('erro','Você já cumpriu o desafio desta semana'); end if;
  if r.desafio_vale_pacote then n := dar_pacotes(v, 1, 'desafio'); end if;
  return json_build_object('ok', true, 'pacotinhos', n);
end $$;

-- Quiz do dia (uma tentativa)
create or replace function responder_quiz(p_token text, p_resposta int) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); q quizzes; ok boolean; n int := 0;
begin
  select * into q from quizzes where dia = hoje_br();
  if not found then return json_build_object('erro','Não tem quiz hoje'); end if;
  ok := (p_resposta = q.correta);
  insert into respostas_quiz (quiz_id, membro_id, acertou) values (q.id, v, ok) on conflict do nothing;
  if not found then return json_build_object('erro','Você já respondeu o quiz de hoje'); end if;
  if ok and q.vale_pacote then n := dar_pacotes(v, 1, 'quiz'); end if;
  return json_build_object('acertou', ok, 'correta', q.correta, 'pacotinhos', n);
end $$;

-- Sugestões de troca: minhas repetidas × faltantes dos outros, e vice-versa
create or replace function sugestoes_troca(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); so_dourada boolean;
begin
  perform expirar_trocas();
  select coalesce((select dourada_so_por_dourada from temporadas where status = 'atual'), false) into so_dourada;
  return (select coalesce(json_agg(x), '[]') from (
    select o.id as membro_id, o.nome, mi.id as minha_repetida,
           fig_json(mi.figurinha_id) as dou, fig_json(su.figurinha_id) as recebo
    from minhas_figurinhas mi
    join figurinhas fm on fm.id = mi.figurinha_id
    join minhas_figurinhas su on su.membro_id <> v and su.situacao = 'na_mao'
    join figurinhas fs on fs.id = su.figurinha_id
    join membros o on o.id = su.membro_id
    where mi.membro_id = v and mi.situacao = 'na_mao' and e_repetida(mi.id) and e_repetida(su.id)
      and not exists (select 1 from minhas_figurinhas z where z.membro_id = v and z.figurinha_id = su.figurinha_id)
      and not exists (select 1 from minhas_figurinhas z where z.membro_id = su.membro_id and z.figurinha_id = mi.figurinha_id)
      and (not so_dourada or (fm.tipo = 'dourada') = (fs.tipo = 'dourada'))
    limit 30) x);
end $$;

-- Propor troca
create or replace function propor_troca(p_token text, p_minha uuid, p_para uuid, p_pedida uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); m minhas_figurinhas; t temporadas := temporada_atual();
        td text; tp text; nova uuid;
begin
  perform expirar_trocas();
  if p_para = v then return json_build_object('erro','Escolha outra pessoa'); end if;
  select * into m from minhas_figurinhas where id = p_minha and membro_id = v for update;
  if not found or m.situacao <> 'na_mao' or not e_repetida(m.id) then
    return json_build_object('erro','Só dá pra oferecer figurinha repetida');
  end if;
  if exists (select 1 from minhas_figurinhas where membro_id = v and figurinha_id = p_pedida) then
    return json_build_object('erro','Você já tem essa figurinha');
  end if;
  if not exists (select 1 from minhas_figurinhas s where s.membro_id = p_para and s.figurinha_id = p_pedida
                  and s.situacao = 'na_mao' and e_repetida(s.id)) then
    return json_build_object('erro','Essa pessoa não tem essa figurinha repetida');
  end if;
  select tipo into td from figurinhas where id = m.figurinha_id;
  select tipo into tp from figurinhas where id = p_pedida;
  if coalesce(t.dourada_so_por_dourada, false) and (td = 'dourada') <> (tp = 'dourada') then
    return json_build_object('erro','Dourada só troca por dourada');
  end if;
  update minhas_figurinhas set situacao = 'reservada' where id = m.id;
  insert into trocas (de_membro, para_membro, oferecida, pedida_figurinha, expira_em)
  values (v, p_para, m.id, p_pedida, now() + make_interval(days => coalesce(t.validade_troca_dias, 3)))
  returning id into nova;
  return json_build_object('ok', true, 'troca', nova);
end $$;

-- Minhas propostas (recebidas e enviadas)
create or replace function minhas_trocas(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  perform expirar_trocas();
  return json_build_object(
    'recebidas', (select coalesce(json_agg(json_build_object('id', tr.id, 'de', coalesce(d.nome, 'ex-membro'),
        'recebo', fig_json(mo.figurinha_id), 'dou', fig_json(tr.pedida_figurinha), 'expira_em', tr.expira_em)
        order by tr.criada_em), '[]')
      from trocas tr left join membros d on d.id = tr.de_membro left join minhas_figurinhas mo on mo.id = tr.oferecida
      where tr.para_membro = v and tr.status = 'pendente'),
    'enviadas', (select coalesce(json_agg(json_build_object('id', tr.id, 'para', coalesce(p.nome, 'ex-membro'),
        'dou', fig_json(mo.figurinha_id), 'recebo', fig_json(tr.pedida_figurinha), 'expira_em', tr.expira_em)
        order by tr.criada_em), '[]')
      from trocas tr left join membros p on p.id = tr.para_membro left join minhas_figurinhas mo on mo.id = tr.oferecida
      where tr.de_membro = v and tr.status = 'pendente'));
end $$;

-- Aceitar ou recusar (a troca acontece nos dois lados ao mesmo tempo)
create or replace function responder_troca(p_token text, p_troca uuid, p_aceitar boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); tr trocas; mo minhas_figurinhas; meu uuid;
begin
  perform expirar_trocas();
  select * into tr from trocas where id = p_troca and para_membro = v for update;
  if not found or tr.status <> 'pendente' then return json_build_object('erro','Essa proposta não está mais disponível'); end if;

  if not p_aceitar then
    update minhas_figurinhas set situacao = 'na_mao' where id = tr.oferecida and situacao = 'reservada';
    update trocas set status = 'recusada', resolvida_em = now() where id = tr.id;
    return json_build_object('ok', true);
  end if;

  select * into mo from minhas_figurinhas where id = tr.oferecida for update;
  select s.id into meu from minhas_figurinhas s
   where s.membro_id = v and s.figurinha_id = tr.pedida_figurinha and s.situacao = 'na_mao' and e_repetida(s.id)
   order by s.obtida_em desc limit 1 for update;

  if mo.id is null or mo.situacao <> 'reservada' or mo.membro_id is distinct from tr.de_membro or meu is null then
    update minhas_figurinhas set situacao = 'na_mao' where id = tr.oferecida and situacao = 'reservada';
    update trocas set status = 'cancelada', resolvida_em = now() where id = tr.id;
    return json_build_object('erro','Uma das figurinhas não está mais disponível. A troca foi cancelada.');
  end if;

  update minhas_figurinhas set membro_id = v, situacao = 'na_mao', origem = 'troca', obtida_em = now() where id = mo.id;
  update minhas_figurinhas set membro_id = tr.de_membro, situacao = 'na_mao', origem = 'troca', obtida_em = now() where id = meu;
  update trocas set status = 'aceita', resolvida_em = now() where id = tr.id;
  return json_build_object('ok', true);
end $$;

-- Cancelar uma proposta que eu enviei
create or replace function cancelar_troca(p_token text, p_troca uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); tr trocas;
begin
  select * into tr from trocas where id = p_troca and de_membro = v and status = 'pendente' for update;
  if not found then return json_build_object('erro','Essa proposta não está mais pendente'); end if;
  update minhas_figurinhas set situacao = 'na_mao' where id = tr.oferecida and situacao = 'reservada';
  update trocas set status = 'cancelada', resolvida_em = now() where id = tr.id;
  return json_build_object('ok', true);
end $$;

-- Ajudantes internos não podem ser chamados pelo app
revoke execute on function temporada_atual() from public, anon, authenticated;
revoke execute on function regras_atuais() from public, anon, authenticated;
revoke execute on function dar_pacotes(uuid, int, text) from public, anon, authenticated;
revoke execute on function e_repetida(uuid) from public, anon, authenticated;
revoke execute on function fig_json(uuid) from public, anon, authenticated;
revoke execute on function expirar_trocas() from public, anon, authenticated;
