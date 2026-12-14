-- 005: enquadramento da foto de cada figurinha (o app monta a figurinha com o molde)
alter table figurinhas
  add column if not exists foto_x    numeric not null default 0,
  add column if not exists foto_y    numeric not null default 0,
  add column if not exists foto_zoom numeric not null default 1;

alter table figurinhas drop constraint if exists figurinhas_foto_zoom_check;
alter table figurinhas add constraint figurinhas_foto_zoom_check check (foto_zoom between 1 and 4);

-- imagem_url agora guarda só a FOTO (o molde, o número e o nome são do app)
create or replace function fig_json(p_fig uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('id', f.id, 'numero', f.numero, 'nome', f.nome, 'sigla', f.sigla,
    'tipo', f.tipo, 'formato', f.formato, 'imagem', f.imagem_url,
    'foto_x', f.foto_x, 'foto_y', f.foto_y, 'foto_zoom', f.foto_zoom,
    'pagina_id', f.pagina_id, 'posicao', f.posicao, 'temporada_id', t.id, 'temporada', t.nome,
    'historica', t.status <> 'atual', 'estilo', t.estilo_figurinha, 'fundo', t.fundo_figurinha,
    'verso', t.verso_figurinha)
  from figurinhas f join temporadas t on t.id = f.temporada_id where f.id = p_fig
$$;
revoke execute on function fig_json(uuid) from public, anon, authenticated;

-- Cadastro do núcleo passa a salvar também o enquadramento
create or replace function nucleo_figurinha(p_token text, p_pin text, p_id uuid, p_dados jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r figurinhas; nome_limpo text := nullif(trim(p_dados->>'nome'), '');
begin
  perform nucleo(p_token, p_pin);
  if (p_dados->>'imagem_url') is not null and not coalesce((p_dados->>'foto_autorizada')::boolean, false) then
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
  if r.nome is not null and not r.foto_autorizada then r.foto_autorizada := true; end if;
  update figurinhas set temporada_id = r.temporada_id, pagina_id = r.pagina_id, numero = r.numero,
    posicao = r.posicao, formato = r.formato, tipo = r.tipo, nome = r.nome, sigla = r.sigla,
    imagem_url = r.imagem_url, foto_autorizada = r.foto_autorizada,
    foto_x = r.foto_x, foto_y = r.foto_y, foto_zoom = r.foto_zoom
   where id = r.id;
  return json_build_object('ok', true, 'id', r.id, 'reservado', r.nome is null);
end $$;