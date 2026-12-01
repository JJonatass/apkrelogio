-- =====================================================================
-- CuidaTech · Módulo de queda no relógio (RF27, RF41–RF43, CU10, CU11)
-- Migração versionada: não edite depois de aplicada (doc. 8.3.4).
-- Pré-requisito: database/schema.sql v0.3 (Anexo B).
-- =====================================================================

-- 1) Detalhes do evento (ex.: batimentos lidos no relógio). Não é diagnóstico (RN13).
alter table public.care_events
  add column if not exists details jsonb not null default '{}'::jsonb;
alter table public.care_events
  add constraint care_events_details_size check (pg_column_size(details) <= 2048);

-- 2) Dispositivos: auditoria básica e unicidade
alter table public.devices
  add column if not exists created_at   timestamptz not null default now(),
  add column if not exists last_seen_at timestamptz;

-- Alfabeto sem caracteres ambíguos (sem 0, O, 1, I, L): 31 símbolos, 12 posições.
alter table public.devices
  add constraint devices_pairing_code_fmt
  check (pairing_code is null or pairing_code ~ '^[A-HJKMNP-Z2-9]{12}$');
create unique index if not exists devices_pairing_code_uk
  on public.devices (pairing_code) where pairing_code is not null;
create unique index if not exists devices_token_hash_uk
  on public.devices (token_hash) where token_hash is not null;
create index if not exists devices_elder_idx on public.devices (elder_id);

-- 3) Transições de estado do evento: naFila -> recebido -> verificado (doc. 8.3.2)
create or replace function public.care_events_check_transition() returns trigger
language plpgsql as $$
declare
  rank_old int := case old.status when 'naFila' then 0 when 'recebido' then 1 else 2 end;
  rank_new int := case new.status when 'naFila' then 0 when 'recebido' then 1 else 2 end;
begin
  if new.status = old.status then
    -- mesma situação: só permite mexer em campos de verificação já verificados? não.
    if new.occurred_at is distinct from old.occurred_at or new.elder_id is distinct from old.elder_id
       or new.type is distinct from old.type then
      raise exception 'campos imutáveis do evento' using errcode = '23514';
    end if;
    return new;
  end if;
  if rank_new < rank_old then
    raise exception 'transição inválida: % -> %', old.status, new.status using errcode = '23514';
  end if;
  if new.status = 'verificado' and (new.verified_by is null or new.verified_at is null) then
    raise exception 'verificado exige verified_by e verified_at' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists care_events_transition on public.care_events;
create trigger care_events_transition before update on public.care_events
  for each row execute function public.care_events_check_transition();

-- 4) Gerar código de pareamento (responsável, no celular) -----------------
create or replace function public.create_pairing_code(p_elder uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_family  uuid;
  v_alpha   constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code    text;
  v_exp     timestamptz := now() + interval '10 minutes';
  v_byte    int;
begin
  select family_id into v_family from elders where id = p_elder;
  if v_family is null or auth.uid() is null or not exists (
       select 1 from family_members
       where family_id = v_family and user_id = auth.uid() and role = 'responsavel') then
    raise exception 'apenas o responsável pode conectar o relógio' using errcode = '42501';
  end if;

  -- só um código pendente por idoso (o anterior é descartado)
  delete from devices where elder_id = p_elder and token_hash is null;

  loop
    v_code := '';
    while length(v_code) < 12 loop
      v_byte := get_byte(gen_random_bytes(1), 0);
      continue when v_byte >= 248;                       -- 31 * 8: sem viés
      v_code := v_code || substr(v_alpha, 1 + (v_byte % 31), 1);
    end loop;
    exit when not exists (select 1 from devices where pairing_code = v_code);
  end loop;

  insert into devices (elder_id, pairing_code, code_expires_at) values (p_elder, v_code, v_exp);
  insert into audit_log (user_id, action, entity, entity_id)
    values (auth.uid(), 'pairing_code_created', 'elders', p_elder);
  return json_build_object('code', v_code, 'expires_at', v_exp);
end $$;
revoke all on function public.create_pairing_code(uuid) from public, anon;
grant execute on function public.create_pairing_code(uuid) to authenticated;

-- 5) Trocar o código pela credencial do relógio (Edge Function, service_role) ----
-- Uso único (RN07), validade 10 min, revoga o relógio anterior (RF42).
create or replace function public.redeem_pairing_code(p_code text, p_token_hash text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_code   text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_dev    devices%rowtype;
  v_name   text;
begin
  if length(coalesce(p_token_hash, '')) < 32 then raise exception 'hash inválido'; end if;

  select * into v_dev from devices
   where pairing_code = v_code and code_expires_at > now()
     and token_hash is null and not revoked
   for update;
  if not found then return null; end if;   -- inexistente, expirado ou já usado: mesma resposta

  -- novo relógio revoga o anterior
  update devices set revoked = true
   where elder_id = v_dev.elder_id and id <> v_dev.id and token_hash is not null;

  update devices set pairing_code = null, code_expires_at = null,
         token_hash = p_token_hash, revoked = false, last_seen_at = now()
   where id = v_dev.id;
  update elders set watch_linked = true where id = v_dev.elder_id returning name into v_name;
  insert into audit_log (user_id, action, entity, entity_id)
    values (null, 'watch_linked', 'devices', v_dev.id);

  return json_build_object('device_id', v_dev.id, 'elder_id', v_dev.elder_id, 'elder_name', v_name);
end $$;
revoke all on function public.redeem_pairing_code(text, text) from public, anon, authenticated;
grant execute on function public.redeem_pairing_code(text, text) to service_role;

-- 6) Desvincular (responsável) — S36: novos envios são bloqueados, histórico fica
create or replace function public.unlink_watch(p_elder uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_family uuid;
begin
  select family_id into v_family from elders where id = p_elder;
  if v_family is null or auth.uid() is null or not exists (
       select 1 from family_members
       where family_id = v_family and user_id = auth.uid() and role = 'responsavel') then
    raise exception 'apenas o responsável pode desvincular o relógio' using errcode = '42501';
  end if;
  update devices set revoked = true where elder_id = p_elder and token_hash is not null;
  delete from devices where elder_id = p_elder and token_hash is null;
  update elders set watch_linked = false where id = p_elder;
  insert into audit_log (user_id, action, entity, entity_id)
    values (auth.uid(), 'watch_unlinked', 'elders', p_elder);
end $$;
revoke all on function public.unlink_watch(uuid) from public, anon;
grant execute on function public.unlink_watch(uuid) to authenticated;

-- 7) Receber evento do relógio (Edge Function watch-event, service_role) ----
-- Idempotente por id (RNF05/RF24): reenvio da fila não duplica.
-- occurred_at = horário do relógio; received_at = horário do servidor (RN08).
create or replace function public.accept_watch_event(
  p_token_hash text, p_id uuid, p_type text, p_occurred_at timestamptz,
  p_lat double precision, p_lng double precision, p_details jsonb
) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_dev      devices%rowtype;
  v_family   uuid;
  v_rows     int;
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;

  if p_type not in ('sos','perdido','estouBem','quedaPossivel','teste') then
    raise exception 'tipo de evento inválido' using errcode = '22023';
  end if;

  insert into care_events (id, elder_id, type, status, occurred_at, received_at, lat, lng, details)
  values (p_id, v_dev.elder_id, p_type, 'recebido',
          least(p_occurred_at, now()),             -- relógio adiantado não vira "futuro"
          now(), p_lat, p_lng, coalesce(p_details, '{}'::jsonb))
  on conflict (id) do nothing;
  get diagnostics v_rows = row_count;

  update devices set last_seen_at = now() where id = v_dev.id;
  select family_id into v_family from elders where id = v_dev.elder_id;
  return json_build_object('elder_id', v_dev.elder_id, 'family_id', v_family,
                           'inserted', v_rows > 0);
end $$;
revoke all on function public.accept_watch_event(text, uuid, text, timestamptz, double precision, double precision, jsonb)
  from public, anon, authenticated;
grant execute on function public.accept_watch_event(text, uuid, text, timestamptz, double precision, double precision, jsonb)
  to service_role;
