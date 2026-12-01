-- =====================================================================
-- CuidaTech · Cadastro: família, convites e membros (RF06–RF10, CU02)
-- Pré-requisitos: database/schema.sql (Anexo B) e a migração do módulo de queda.
-- Por que existe: pela doc, invites e family_members não aceitam escrita do cliente;
-- então criar família, convidar e aceitar convite passam por funções com regras no servidor.
-- =====================================================================

-- 0) Correção do Anexo B: o gatilho gravava name = '' quando o cadastro vinha sem nome,
--    o que viola o check (1 a 80 caracteres) e derrubava o cadastro.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  v_name := left(coalesce(nullif(btrim(new.raw_user_meta_data->>'name'), ''),
                          nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
                          'Usuário'), 80);
  insert into profiles (id, name, lgpd_consent_at) values (new.id, v_name, now());
  return new;
end $$;

-- 1) Criar família: quem cria vira responsável.
create or replace function public.create_family(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_id uuid;
begin
  if v_uid is null then raise exception 'não autenticado' using errcode = '42501'; end if;
  p_name := btrim(coalesce(p_name, ''));
  if char_length(p_name) not between 1 and 80 then
    raise exception 'nome da família inválido' using errcode = '22023';
  end if;
  insert into families (name, created_by) values (p_name, v_uid) returning id into v_id;
  insert into family_members (family_id, user_id, role) values (v_id, v_uid, 'responsavel');
  insert into audit_log (user_id, action, entity, entity_id) values (v_uid, 'family_created', 'families', v_id);
  return v_id;
end $$;

-- 2) Convite (só responsável): código de 8 caracteres, uso único, 7 dias. Papel: cuidador ou visualização.
create or replace function public.create_invite(p_family uuid, p_role text) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_alpha constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code text; v_exp timestamptz;
begin
  if v_uid is null or not exists (select 1 from family_members
       where family_id = p_family and user_id = v_uid and role = 'responsavel') then
    raise exception 'apenas o responsável convida' using errcode = '42501';
  end if;
  if p_role not in ('cuidador', 'visualizacao') then
    raise exception 'papel inválido' using errcode = '22023';
  end if;
  loop
    v_code := '';
    for i in 1..8 loop
      v_code := v_code || substr(v_alpha, 1 + (get_byte(gen_random_bytes(1), 0) % 31), 1);
    end loop;
    exit when not exists (select 1 from invites where code = v_code);
  end loop;
  v_exp := now() + interval '7 days';
  insert into invites (code, family_id, role, expires_at) values (v_code, p_family, p_role, v_exp);
  insert into audit_log (user_id, action, entity, entity_id) values (v_uid, 'invite_created', 'families', p_family);
  return json_build_object('code', v_code, 'expires_at', v_exp, 'role', p_role);
end $$;

-- 3) Aceitar convite: entra na família com o papel do convite. Uso único.
create or replace function public.accept_invite(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_inv invites%rowtype;
begin
  if v_uid is null then raise exception 'não autenticado' using errcode = '42501'; end if;
  p_code := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
  select * into v_inv from invites where code = p_code for update;
  if not found or v_inv.used_by is not null or v_inv.expires_at < now() then
    raise exception 'convite inválido ou expirado' using errcode = 'P0002';
  end if;
  if exists (select 1 from family_members where family_id = v_inv.family_id and user_id = v_uid) then
    raise exception 'você já faz parte desta família' using errcode = '23505';
  end if;
  insert into family_members (family_id, user_id, role) values (v_inv.family_id, v_uid, v_inv.role);
  update invites set used_by = v_uid where code = p_code;
  insert into audit_log (user_id, action, entity, entity_id) values (v_uid, 'invite_accepted', 'families', v_inv.family_id);
  return v_inv.family_id;
end $$;

-- 4) Membros com nome (profiles só é visível para o próprio usuário).
create or replace function public.list_members(p_family uuid)
returns table (user_id uuid, name text, role text)
language plpgsql security definer stable set search_path = public as $$
begin
  if not is_member(p_family) then raise exception 'sem acesso' using errcode = '42501'; end if;
  return query select m.user_id, p.name, m.role
    from family_members m join profiles p on p.id = m.user_id
    where m.family_id = p_family order by (m.role = 'responsavel') desc, p.name;
end $$;

-- 5) Remover membro (responsável) ou sair da família (qualquer um). Nunca deixa a família sem responsável.
create or replace function public.remove_member(p_family uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_role text;
begin
  if v_uid is null then raise exception 'não autenticado' using errcode = '42501'; end if;
  if p_user <> v_uid and not exists (select 1 from family_members
       where family_id = p_family and user_id = v_uid and role = 'responsavel') then
    raise exception 'apenas o responsável remove outros membros' using errcode = '42501';
  end if;
  select role into v_role from family_members where family_id = p_family and user_id = p_user;
  if v_role is null then return; end if;
  if v_role = 'responsavel' and (select count(*) from family_members
       where family_id = p_family and role = 'responsavel') <= 1 then
    raise exception 'a família precisa de ao menos um responsável' using errcode = '23514';
  end if;
  delete from family_members where family_id = p_family and user_id = p_user;
  insert into audit_log (user_id, action, entity, entity_id) values (v_uid, 'member_removed', 'families', p_family);
end $$;

revoke all on function public.create_family(text), public.create_invite(uuid, text), public.accept_invite(text),
  public.list_members(uuid), public.remove_member(uuid, uuid) from public, anon;
grant execute on function public.create_family(text), public.create_invite(uuid, text), public.accept_invite(text),
  public.list_members(uuid), public.remove_member(uuid, uuid) to authenticated;
