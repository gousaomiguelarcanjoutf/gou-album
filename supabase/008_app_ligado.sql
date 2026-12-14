-- 008: app ligado (vários álbuns, kit visual, quero receber, editor, zerar, fotos)
-- ---------- Colunas novas ----------
alter table temporadas add column if not exists kit jsonb not null default '{}'::jsonb;
alter table temporadas add column if not exists chance_prateada numeric not null default 0.10;
alter table figurinhas add column if not exists fundo text;
alter table membros add column if not exists quero uuid[] not null default '{}';
alter table config_grupo add column if not exists senha_editor_hash text;
update config_grupo set senha_editor_hash = extensions.crypt('1111', extensions.gen_salt('bf')) where senha_editor_hash is null;

-- ---------- Páginas automáticas ----------
create or replace function gerar_espacos(p_temp uuid, p_n int) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare f int; i int; pg uuid; folhas int;
begin
  if p_n < 1 or p_n > 120 then return json_build_object('erro','Use um número de 1 a 120'); end if;
  folhas := ceil(p_n / 6.0)::int;
  if exists (select 1 from figurinhas x where x.temporada_id = p_temp and x.numero > p_n
             and (x.nome is not null or exists (select 1 from minhas_figurinhas m where m.figurinha_id = x.id))) then
    return json_build_object('erro','Tem figurinha cadastrada nos últimos espaços. Apague ela antes de diminuir.');
  end if;
  delete from figurinhas where temporada_id = p_temp and numero > p_n;
  for f in 1..folhas loop
    insert into paginas (temporada_id, ordem, titulo) values (p_temp, f, '[tema a definir]')
    on conflict (temporada_id, ordem) do nothing;
  end loop;
  delete from paginas where temporada_id = p_temp and ordem > folhas;
  for i in 1..p_n loop
    select id into pg from paginas where temporada_id = p_temp and ordem = ((i - 1) / 6) + 1;
    insert into figurinhas (temporada_id, numero, pagina_id, posicao, formato)
    values (p_temp, i, pg, (i - 1) % 6, case when (i - 1) % 6 in (0, 4, 5) then 'deitada' else 'em_pe' end)
    on conflict (temporada_id, numero) do update set pagina_id = excluded.pagina_id, posicao = excluded.posicao;
  end loop;
  return json_build_object('ok', true);
end $$;
revoke execute on function gerar_espacos(uuid, int) from public, anon, authenticated;

-- ---------- Os 6 álbuns ----------
update temporadas set nome = '2026/2', ordem = 5,
  kit = '{"sel":"26/2","tema":"","logo":"sm","grupo":"São\nMiguel\nArcanjo","topo":"GOU","st_topo":"GOU","tec":"#03115A","det":"#F2C454","pap":"#ECE4CB","fundo":"#03115A","mold":"#C48A3A","foto":"natural","molde":true}'::jsonb,
  textos = '{"rosto":"toda terça, 17h40","fim1":"até terça!","fim2":"17h40 · UTFPR-CP","bvT":"Bem-vindo ao álbum!","bvM":"Você ganhou um pacotinho de boas-vindas. Abre ele e começa sua coleção do 2026/2."}'::jsonb || textos
 where status = 'atual';
insert into temporadas (nome, ordem, status, kit, textos) values
 ('2023/1 – 2024/2', 1, 'anterior', '{"sel":"23–24","tema":"O início de tudo","logo":"chama","logo_arquivo":"img/logos/chama%20antigo.png","grupo":"Chama\nUniversitária","topo":"GOU","st_topo":"GOU","tec":"#3C0145","det":"#ECE4CB","pap":"#ECE4CB","fundo":"#3C0145","mold":"#ECE4CB","foto":"sepia"}', '{"fim2":"2023/1 – 2024/2"}'),
 ('2025/1', 2, 'anterior', '{"sel":"25/1","tema":"O começo de uma amizade","logo":"chama","logo_arquivo":"img/logos/chama%202025.png","grupo":"Chama\nUniversitária","topo":"GOU","st_topo":"GOU","tec":"#000080","det":"#F9F9F9","pap":"#F9F9F9","fundo":"#000080","mold":"#F9F9F9","foto":"desbotada"}', '{"fim2":"2025/1"}'),
 ('2025/2', 3, 'anterior', '{"sel":"25/2","tema":"O dia em que ganhamos nome","logo":"sm","grupo":"São\nMiguel\nArcanjo","topo":"GOU","st_topo":"GOU","tec":"#09142E","det":"#F2C454","pap":"#ECE4CB","fundo":"#09142E","mold":"#F2C454","foto":"solene"}', '{"fim2":"2025/2"}'),
 ('2026/1', 4, 'anterior', '{"sel":"26/1","tema":"","logo":"sm","grupo":"São\nMiguel\nArcanjo","topo":"GOU","st_topo":"GOU","tec":"#054BE7","det":"#F9F9F9","pap":"#F9F9F9","fundo":"#054BE7","mold":"#F9F9F9","foto":"natural"}', '{"fim2":"2026/1"}'),
 ('2027/1', 6, 'rascunho', '{"sel":"27/1","tema":"","logo":"sm","grupo":"São\nMiguel\nArcanjo","topo":"GOU","st_topo":"GOU","tec":"#03115A","det":"#F2C454"}', '{}')
on conflict (ordem) do nothing;

select gerar_espacos(t.id, 24) from temporadas t
 where t.status = 'anterior' and not exists (select 1 from figurinhas f where f.temporada_id = t.id);
select gerar_espacos(t.id, 36) from temporadas t
 where t.status = 'atual' and (select count(*) from figurinhas f where f.temporada_id = t.id) < 36;

-- Figurinhas de teste do 2026/2 (troque pelos nomes reais no app)
update figurinhas f set nome = v.nome, sigla = v.sigla, tipo = v.tipo, foto_autorizada = true
from (values (1,'São Miguel','SM','dourada'),(2,'Santa Rita','SR','normal'),(4,'Santo Expedito','SE','normal'),(5,'Nosso símbolo','GOU','prateada'),
 (6,'Coordenação','CO','normal'),(7,'Um só corpo','UC','dourada'),(8,'Música','♪','normal'),(10,'Acolhida','AC','normal'),(11,'Pregação','PR','normal'),
 (12,'Se faça pequeno','SP','normal'),(13,'N. Sra. de Fátima','NSF','dourada'),(14,'Arraiá','AR','normal'),(15,'Rosário','R','normal'),
 (16,'Quem foi junto','QJ','normal'),(18,'Puxou a fila','PF','normal'),(19,'São Carlo Acutis','CA','dourada'),(20,'João 15','J15','normal'),
 (21,'Quaresma','QU','normal'),(24,'Você, que chegou','VC','normal')) v(numero, nome, sigla, tipo)
where f.temporada_id = (select id from temporadas where status = 'atual') and f.numero = v.numero and f.nome is null;
update paginas p set titulo = v.titulo, nota = v.nota
from (values (1,'Quem nos guarda','nossos protetores'),(2,'Terça, 17h40','toda semana'),(3,'Pé na estrada','quem foi lembra'),(4,'Nunca sozinhos','um por todos')) v(ordem, titulo, nota)
where p.temporada_id = (select id from temporadas where status = 'atual') and p.ordem = v.ordem and p.titulo = '[tema a definir]';

-- ---------- Dados de figurinha (com fundo) ----------
create or replace function fig_json(p_fig uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('id', f.id, 'numero', f.numero, 'nome', f.nome, 'sigla', f.sigla,
    'tipo', f.tipo, 'formato', f.formato, 'imagem', f.imagem_url, 'fundo', f.fundo,
    'foto_x', f.foto_x, 'foto_y', f.foto_y, 'foto_zoom', f.foto_zoom,
    'pagina_id', f.pagina_id, 'posicao', f.posicao, 'temporada_id', t.id, 'temporada', t.nome)
  from figurinhas f join temporadas t on t.id = f.temporada_id where f.id = p_fig
$$;
revoke execute on function fig_json(uuid) from public, anon, authenticated;

-- ---------- Tela inicial ----------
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
    'nucleo', (select nucleo from membros where id = v),
    'temporada', case when t.id is null then null else json_build_object('id', t.id, 'nome', t.nome, 'limite_dia', t.limite_pacotes_dia) end,
    'pacotinhos_fechados', (select count(*) from pacotinhos where membro_id = v and aberto_em is null),
    'boas_vindas', exists (select 1 from pacotinhos where membro_id = v and origem = 'boas_vindas' and aberto_em is null),
    'bv', (select json_build_object('titulo', textos->>'bvT', 'mensagem', textos->>'bvM') from temporadas where status = 'atual'),
    'proximo_encontro', case when a.especial_data is not null and a.especial_data >= hoje_br()
        then json_build_object('data', a.especial_data, 'horario', a.especial_horario, 'local', a.especial_local, 'especial', true)
        else json_build_object('dia_semana', a.dia_semana, 'horario', a.horario, 'local', a.local, 'especial', false) end,
    'semana', json_build_object('pacotes_presenca', r.pacotes_presenca,
        'desafio_ativo', r.desafio_ativo, 'desafio_texto', r.desafio_texto, 'desafio_vale', r.desafio_vale_pacote,
        'desafio_cumprido', exists (select 1 from desafios_cumpridos where semana_inicio = r.semana_inicio and membro_id = v)),
    'quiz', case when q.id is null then null else json_build_object('pergunta', q.pergunta, 'respostas', q.respostas,
        'vale', q.vale_pacote, 'respondido', exists (select 1 from respostas_quiz where quiz_id = q.id and membro_id = v)) end,
    'mao', (select coalesce(json_agg(json_build_object('exemplar', m.id, 'situacao', m.situacao,
              'repetida', e_repetida(m.id), 'figurinha', fig_json(m.figurinha_id)) order by m.obtida_em), '[]')
            from minhas_figurinhas m where m.membro_id = v and m.situacao in ('na_mao','reservada')));
end $$;

-- ---------- Estante ----------
create or replace function estante(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); q uuid[];
begin
  select quero into q from membros where id = v;
  return (select coalesce(json_agg(json_build_object('id', t.id, 'nome', t.nome, 'status', t.status, 'ordem', t.ordem,
      'kit', t.kit, 'textos', t.textos, 'quero', t.id = any(q),
      'nomeadas', (select count(*) from figurinhas f where f.temporada_id = t.id and f.nome is not null and not f.arquivada),
      'coladas', (select count(*) from minhas_figurinhas m join figurinhas f on f.id = m.figurinha_id
                   where m.membro_id = v and m.situacao = 'colada' and f.temporada_id = t.id)) order by t.ordem), '[]')
    from temporadas t);
end $$;

create or replace function definir_quero(p_token text, p_ids uuid[]) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  update membros set quero = coalesce(p_ids, '{}') where id = v;
  return json_build_object('ok', true);
end $$;

-- ---------- Álbum (espaço vazio: só número, formato e posição) ----------
create or replace function album(p_token text, p_temporada uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token);
begin
  if not exists (select 1 from temporadas where id = p_temporada and status in ('atual','anterior','encerrada')) then
    return json_build_object('erro','Álbum não encontrado');
  end if;
  return json_build_object(
    'temporada', (select json_build_object('id', t.id, 'nome', t.nome, 'status', t.status, 'kit', t.kit, 'textos', t.textos)
                    from temporadas t where t.id = p_temporada),
    'paginas', (select coalesce(json_agg(json_build_object('id', p.id, 'ordem', p.ordem, 'titulo', p.titulo, 'nota', p.nota,
        'espacos', (select coalesce(jsonb_agg(
            case when exists (select 1 from minhas_figurinhas m where m.membro_id = v and m.figurinha_id = f.id and m.situacao = 'colada')
              then fig_json(f.id)::jsonb || jsonb_build_object('colada', true)
              else jsonb_build_object('id', f.id, 'numero', f.numero, 'formato', f.formato, 'posicao', f.posicao, 'colada', false) end
            order by f.posicao), '[]'::jsonb)
          from figurinhas f where f.pagina_id = p.id and not f.arquivada)) order by p.ordem), '[]')
      from paginas p where p.temporada_id = p_temporada));
end $$;

-- ---------- Abrir pacotinho: 70% do atual, 30% dos antigos marcados ----------
create or replace function abrir_pacotinho(p_token text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := membro_da_sessao(p_token); t temporadas := temporada_atual(); alvo temporadas;
        pk uuid; i int; f uuid; r numeric; tp text; res jsonb := '[]'; ex uuid; rep boolean; q uuid[]; usados uuid[] := '{}';
begin
  if t.id is null then return json_build_object('erro','Nenhum álbum aberto'); end if;
  select id into pk from pacotinhos where membro_id = v and aberto_em is null order by ganho_em limit 1 for update skip locked;
  if pk is null then return json_build_object('erro','Você não tem pacotinhos'); end if;
  update pacotinhos set aberto_em = now() where id = pk;
  select quero into q from membros where id = v;
  alvo := t;
  if random() >= 0.7 then
    select x.* into alvo from temporadas x
     where x.id = any(q) and x.status = 'anterior'
       and exists (select 1 from figurinhas fg where fg.temporada_id = x.id and fg.nome is not null and not fg.arquivada
                    and not exists (select 1 from minhas_figurinhas m where m.membro_id = v and m.figurinha_id = fg.id and m.situacao = 'colada'))
     order by random() limit 1;
    if alvo.id is null then alvo := t; end if;
  end if;
  for i in 1..t.figs_por_pacote loop
    r := random();
    tp := case when r < alvo.chance_dourada then 'dourada' when r < alvo.chance_dourada + alvo.chance_prateada then 'prateada' else 'normal' end;
    f := null;
    select fg.id into f from figurinhas fg where fg.temporada_id = alvo.id and fg.tipo = tp and fg.nome is not null
       and not fg.arquivada and not (fg.id = any(usados)) order by random() limit 1;
    if f is null then
      select fg.id into f from figurinhas fg where fg.temporada_id = alvo.id and fg.nome is not null
         and not fg.arquivada and not (fg.id = any(usados)) order by (fg.tipo = 'normal') desc, random() limit 1;
    end if;
    continue when f is null;
    usados := usados || f;
    rep := exists (select 1 from minhas_figurinhas where membro_id = v and figurinha_id = f);
    insert into minhas_figurinhas (membro_id, figurinha_id, origem, pacotinho_id) values (v, f, 'pacotinho', pk) returning id into ex;
    res := res || jsonb_build_array(jsonb_build_object('exemplar', ex, 'repetida', rep, 'figurinha', fig_json(f)::jsonb));
  end loop;
  if jsonb_array_length(res) = 0 then raise exception 'Ainda não há figurinhas prontas neste álbum'; end if;
  return json_build_object('temporada_id', alvo.id,
    'figurinhas', (select jsonb_agg(x order by (x->'figurinha'->>'tipo') = 'dourada') from jsonb_array_elements(res) x));
end $$;

-- ---------- Encontro com código de 4 números ----------
create or replace function nucleo_abrir_encontro(p_token text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare cod text := lpad((floor(random() * 10000))::int::text, 4, '0'); r regras_semana;
begin
  perform nucleo(p_token, p_pin);
  r := regras_atuais();
  update encontros set fechado_em = now() where fechado_em is null;
  insert into encontros (codigo_hash, pacotes) values (crypt(cod, gen_salt('bf')), r.pacotes_presenca);
  return json_build_object('codigo', cod, 'pacotes', r.pacotes_presenca);
end $$;

-- ---------- Cadastro de figurinha (com fundo) ----------
create or replace function nucleo_figurinha(p_token text, p_pin text, p_id uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r figurinhas; nome_limpo text := nullif(trim(p_dados->>'nome'), '');
begin
  perform nucleo(p_token, p_pin);
  select * into r from figurinhas where id = p_id for update;
  if not found then return json_build_object('erro','Figurinha não encontrada'); end if;
  r := jsonb_populate_record(r, (p_dados - 'id' - 'arquivada' - 'temporada_id' - 'numero' - 'pagina_id' - 'posicao') || jsonb_build_object('nome', nome_limpo));
  r.foto_autorizada := true;
  update figurinhas set formato = r.formato, tipo = r.tipo, nome = r.nome, sigla = r.sigla, imagem_url = r.imagem_url,
    foto_autorizada = true, foto_x = r.foto_x, foto_y = r.foto_y, foto_zoom = r.foto_zoom, fundo = r.fundo
   where id = r.id;
  return json_build_object('ok', true, 'id', r.id, 'reservado', r.nome is null);
end $$;

-- ---------- Editor (senha especial) ----------
create or replace function editor(p_token text, p_pin text, p_senha text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid := nucleo(p_token, p_pin);
begin
  if not exists (select 1 from config_grupo where senha_editor_hash = crypt(p_senha, senha_editor_hash)) then
    raise exception 'senha_editor_incorreta';
  end if;
  return v;
end $$;
revoke execute on function editor(text, text, text) from public, anon, authenticated;

create or replace function editor_entrar(p_token text, p_pin text, p_senha text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  if not exists (select 1 from config_grupo where senha_editor_hash = crypt(p_senha, senha_editor_hash)) then
    return json_build_object('erro','Senha incorreta');
  end if;
  return json_build_object('ok', true);
end $$;

create or replace function editor_album(p_token text, p_pin text, p_senha text, p_temp uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r json; pg jsonb;
begin
  perform editor(p_token, p_pin, p_senha);
  if p_dados ? 'espacos' then
    r := gerar_espacos(p_temp, (p_dados->>'espacos')::int);
    if r->>'erro' is not null then return r; end if;
  end if;
  if p_dados ? 'tema' then update temporadas set kit = kit || jsonb_build_object('tema', coalesce(p_dados->>'tema', '')) where id = p_temp; end if;
  if p_dados ? 'textos' then
    update temporadas set textos = textos || ((p_dados->'textos') - array(select k from jsonb_object_keys(p_dados->'textos') k where k not in ('rosto','fim1','fim2')))
     where id = p_temp;
  end if;
  if p_dados ? 'bv' then
    update temporadas set textos = textos || jsonb_build_object('bvT', p_dados->'bv'->>'titulo', 'bvM', p_dados->'bv'->>'mensagem') where status = 'atual';
  end if;
  if p_dados ? 'paginas' then
    for pg in select * from jsonb_array_elements(p_dados->'paginas') loop
      update paginas set titulo = coalesce(nullif(trim(pg->>'titulo'), ''), '[tema a definir]'), nota = nullif(trim(pg->>'nota'), '')
       where temporada_id = p_temp and ordem = (pg->>'ordem')::int;
    end loop;
  end if;
  return json_build_object('ok', true);
end $$;

-- Zerar contas (mantém álbuns, figurinhas, textos e senhas)
create or replace function editor_zerar(p_token text, p_pin text, p_senha text, p_confirma text) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  if p_confirma is distinct from 'ZERAR' then return json_build_object('erro','Digite ZERAR para confirmar'); end if;
  perform editor(p_token, p_pin, p_senha);
  delete from trocas; delete from presencas; delete from respostas_quiz; delete from desafios_cumpridos;
  delete from minhas_figurinhas; delete from pacotinhos; delete from sessoes; delete from membros;
  return json_build_object('ok', true);
end $$;

-- Textos e títulos agora só pelo editor
revoke execute on function nucleo_textos(text, text, uuid, jsonb) from public, anon, authenticated;
revoke execute on function nucleo_pagina(text, text, uuid, uuid, int, text, text) from public, anon, authenticated;

-- ---------- Fotos das figurinhas (Storage) ----------
insert into storage.buckets (id, name, public) values ('figurinhas', 'figurinhas', true) on conflict (id) do nothing;
drop policy if exists "figurinhas_envio" on storage.objects;
create policy "figurinhas_envio" on storage.objects for insert to anon, authenticated with check (bucket_id = 'figurinhas');