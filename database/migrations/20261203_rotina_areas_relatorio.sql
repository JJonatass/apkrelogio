-- =====================================================================
-- CuidaTech · Rotina, área combinada e relatório de consulta
-- =====================================================================

-- 1) Rotina: o "feito hoje" vem de registros por dia (routine_items.done_today não zera sozinho
--    sem agendador). Mesmo desenho dos remédios: o último registro do dia vale.
create table if not exists public.routine_logs (
  id uuid primary key default gen_random_uuid(),
  routine_id uuid not null references public.routine_items(id) on delete cascade,
  done boolean not null,
  logged_at timestamptz not null default now()
);
create index if not exists routine_logs_idx on public.routine_logs (routine_id, logged_at desc);
alter table public.routine_logs enable row level security;
create policy "ver registros de rotina" on public.routine_logs for select
  using (is_member(family_of_elder((select r.elder_id from routine_items r where r.id = routine_id))));
create policy "gravar registros de rotina" on public.routine_logs for insert
  with check (can_write(family_of_elder((select r.elder_id from routine_items r where r.id = routine_id))));
grant select, insert, update, delete on public.routine_logs to anon, authenticated, service_role;

-- 2) O relógio passa a enviar "foraArea" (saiu da área combinada).
create or replace function public.accept_watch_event(
  p_token_hash text, p_id uuid, p_type text, p_occurred_at timestamptz,
  p_lat double precision, p_lng double precision, p_details jsonb
) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_dev    devices%rowtype;
  v_family uuid;
  v_rows   int;
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;

  if p_type not in ('sos','perdido','estouBem','quedaPossivel','teste','foraArea') then
    raise exception 'tipo de evento inválido' using errcode = '22023';
  end if;

  insert into care_events (id, elder_id, type, status, occurred_at, received_at, lat, lng, details)
  values (p_id, v_dev.elder_id, p_type, 'recebido', least(p_occurred_at, now()), now(),
          p_lat, p_lng, coalesce(p_details, '{}'::jsonb))
  on conflict (id) do nothing;
  get diagnostics v_rows = row_count;

  update devices set last_seen_at = now() where id = v_dev.id;
  select family_id into v_family from elders where id = v_dev.elder_id;
  return json_build_object('elder_id', v_dev.elder_id, 'family_id', v_family, 'inserted', v_rows > 0);
end $$;

-- 3) Áreas que o relógio deve vigiar: só as ativas E combinadas com a pessoa (authorized_at preenchido).
--    Chamada pela Edge Function watch-config com o token do dispositivo.
create or replace function public.watch_geofences(p_token_hash text) returns json
language plpgsql security definer set search_path = public as $$
declare v_dev devices%rowtype;
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;
  update devices set last_seen_at = now() where id = v_dev.id;
  return coalesce((
    select json_agg(json_build_object('id', g.id, 'name', g.name, 'lat', g.center_lat, 'lng', g.center_lng, 'radius', g.radius_m))
    from geofences g
    where g.elder_id = v_dev.elder_id and g.active and g.authorized_at is not null
  ), '[]'::json);
end $$;
revoke all on function public.watch_geofences(text) from public, anon, authenticated;
grant execute on function public.watch_geofences(text) to service_role;

-- 4) Relatório de consulta: o PDF é montado no aparelho; aqui só fica a trilha de auditoria (LGPD: quem exportou o quê).
create or replace function public.log_report_export(p_elder uuid, p_days int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not is_member(family_of_elder(p_elder)) then
    raise exception 'sem acesso' using errcode = '42501';
  end if;
  insert into audit_log (user_id, action, entity, entity_id) values (auth.uid(), 'report_exported_' || p_days::text || 'd', 'elders', p_elder);
end $$;
revoke all on function public.log_report_export(uuid, int) from public, anon;
grant execute on function public.log_report_export(uuid, int) to authenticated;
