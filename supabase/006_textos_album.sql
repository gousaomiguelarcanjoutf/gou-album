-- 006: textos editáveis do álbum + cadastro de figurinha sem exigir autorização
alter table temporadas add column if not exists textos jsonb not null default '{}'::jsonb;
-- textos = { "rosto": "...", "fim1": "...", "fim2": "..." }

-- Núcleo salva os textos do semestre
create or replace function nucleo_textos(p_token text, p_pin text, p_temporada uuid, p_textos jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update temporadas
     set textos = textos || (p_textos - array(select k from jsonb_object_keys(p_textos) k where k not in ('rosto','fim1','fim2')))
   where id = p_temporada;
  if not found then return json_build_object('erro','Semestre não encontrado'); end if;
  return json_build_object('ok', true);
end $$;
grant execute on function nucleo_textos(text, text, uuid, jsonb) to anon, authenticated;

-- O álbum passa a devolver também os textos do semestre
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
        'verso', t.verso_figurinha, 'cor', t.cor_destaque, 'textos', t.textos) from temporadas t where t.id = p_temporada),
    'paginas', (select coalesce(json_agg(json_build_object('id', p.id, 'ordem', p.ordem, 'titulo', p.titulo, 'nota', p.nota,
        'espacos', (select coalesce(jsonb_agg(
            case when exists (select 1 from minhas_figurinhas m where m.membro_id = v and m.figurinha_id = f.id and m.situacao = 'colada')
              then fig_json(f.id)::jsonb || jsonb_build_object('colada', true)
              else jsonb_build_object('id', f.id, 'numero', f.numero, 'formato', f.formato,
                                      'posicao', f.posicao, 'colada', false) end
            order by f.posicao), '[]'::jsonb)
          from figurinhas f where f.pagina_id = p.id and not f.arquivada)) order by p.ordem), '[]')
      from paginas p where p.temporada_id = p_temporada));
end $$;

-- Cadastro de figurinha sem exigir a confirmação de autorização
create or replace function nucleo_figurinha(p_token text, p_pin text, p_id uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r figurinhas; nome_limpo text := nullif(trim(p_dados->>'nome'), '');
begin
  perform nucleo(p_token, p_pin);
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
  r.foto_autorizada := true;
  update figurinhas set temporada_id = r.temporada_id, pagina_id = r.pagina_id, numero = r.numero,
    posicao = r.posicao, formato = r.formato, tipo = r.tipo, nome = r.nome, sigla = r.sigla,
    imagem_url = r.imagem_url, foto_autorizada = r.foto_autorizada,
    foto_x = r.foto_x, foto_y = r.foto_y, foto_zoom = r.foto_zoom
   where id = r.id;
  return json_build_object('ok', true, 'id', r.id, 'reservado', r.nome is null);
end $$;