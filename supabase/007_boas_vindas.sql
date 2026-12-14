-- 007: pacotinho de boas-vindas automático no cadastro + textos do cartão
alter table pacotinhos drop constraint if exists pacotinhos_origem_check;
alter table pacotinhos add constraint pacotinhos_origem_check
  check (origem in ('encontro','desafio','quiz','nucleo','boas_vindas'));

-- Toda pessoa nova ganha 1 pacotinho (não conta no limite do dia)
create or replace function dar_boas_vindas() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into pacotinhos (membro_id, origem, conta_limite) values (new.id, 'boas_vindas', false);
  return new;
end $$;
revoke execute on function dar_boas_vindas() from public, anon, authenticated;

drop trigger if exists membros_boas_vindas on membros;
create trigger membros_boas_vindas after insert on membros
  for each row execute function dar_boas_vindas();

-- Textos editáveis agora incluem o cartão de boas-vindas (bvT = título, bvM = mensagem)
create or replace function nucleo_textos(p_token text, p_pin text, p_temporada uuid, p_textos jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform nucleo(p_token, p_pin);
  update temporadas
     set textos = textos || (p_textos - array(select k from jsonb_object_keys(p_textos) k
                                               where k not in ('rosto','fim1','fim2','bvT','bvM')))
   where id = p_temporada;
  if not found then return json_build_object('erro','Semestre não encontrado'); end if;
  return json_build_object('ok', true);
end $$;
grant execute on function nucleo_textos(text, text, uuid, jsonb) to anon, authenticated;