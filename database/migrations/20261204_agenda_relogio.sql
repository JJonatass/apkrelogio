-- =====================================================================
-- CuidaTech · Agenda no relógio: lembrete de remédio ("Tomei") e rotina do dia
-- Reaproveita a fila offline e o endpoint watch-event: "tomeiRemedio" e "rotinaFeita" viram
-- registros em medication_logs / routine_logs (não em care_events), idempotentes pelo id (RNF05).
-- "Hoje" é o dia no fuso America/Sao_Paulo (limitação: fuso fixo nesta versão).
-- =====================================================================

-- 1) Agenda do dia para o relógio (Edge Function watch-config, service_role).
create or replace function public.watch_agenda(p_token_hash text) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_dev   devices%rowtype;
  v_start timestamptz := date_trunc('day', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;
  return json_build_object(
    'meds', coalesce((
      select json_agg(json_build_object(
        'id', m.id, 'name', left(m.name, 60), 'dose', left(m.dose, 40), 'time', to_char(m.time, 'HH24:MI'),
        'done', coalesce((select l.taken from medication_logs l
                           where l.medication_id = m.id and l.logged_at >= v_start
                           order by l.logged_at desc limit 1), false)
      ) order by m.time)
      from medications m where m.elder_id = v_dev.elder_id), '[]'::json),
    'routine', coalesce((
      select json_agg(json_build_object(
        'id', r.id, 'title', left(r.title, 60), 'time', to_char(r.time, 'HH24:MI'),
        'done', coalesce((select l.done from routine_logs l
                           where l.routine_id = r.id and l.logged_at >= v_start
                           order by l.logged_at desc limit 1), false)
      ) order by r.time)
      from routine_items r where r.elder_id = v_dev.elder_id), '[]'::json)
  );
end $$;
revoke all on function public.watch_agenda(text) from public, anon, authenticated;
grant execute on function public.watch_agenda(text) to service_role;

-- 2) accept_watch_event: aceita "tomeiRemedio" e "rotinaFeita" (details.item_id).
create or replace function public.accept_watch_event(
  p_token_hash text, p_id uuid, p_type text, p_occurred_at timestamptz,
  p_lat double precision, p_lng double precision, p_details jsonb
) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_dev    devices%rowtype;
  v_family uuid;
  v_rows   int;
  v_item   uuid;
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;

  select family_id into v_family from elders where id = v_dev.elder_id;

  if p_type in ('tomeiRemedio', 'rotinaFeita') then
    begin
      v_item := (p_details ->> 'item_id')::uuid;
    exception when others then
      raise exception 'item inválido' using errcode = '22023';
    end;
    if p_type = 'tomeiRemedio' then
      if not exists (select 1 from medications where id = v_item and elder_id = v_dev.elder_id) then
        raise exception 'item inválido' using errcode = '22023';
      end if;
      insert into medication_logs (id, medication_id, taken, logged_at)
      values (p_id, v_item, true, least(p_occurred_at, now())) on conflict (id) do nothing;
    else
      if not exists (select 1 from routine_items where id = v_item and elder_id = v_dev.elder_id) then
        raise exception 'item inválido' using errcode = '22023';
      end if;
      insert into routine_logs (id, routine_id, done, logged_at)
      values (p_id, v_item, true, least(p_occurred_at, now())) on conflict (id) do nothing;
    end if;
    get diagnostics v_rows = row_count;
    update devices set last_seen_at = now() where id = v_dev.id;
    return json_build_object('elder_id', v_dev.elder_id, 'family_id', v_family, 'inserted', v_rows > 0, 'kind', 'log');
  end if;

  if p_type not in ('sos','perdido','estouBem','quedaPossivel','teste','foraArea') then
    raise exception 'tipo de evento inválido' using errcode = '22023';
  end if;

  insert into care_events (id, elder_id, type, status, occurred_at, received_at, lat, lng, details)
  values (p_id, v_dev.elder_id, p_type, 'recebido', least(p_occurred_at, now()), now(),
          p_lat, p_lng, coalesce(p_details, '{}'::jsonb))
  on conflict (id) do nothing;
  get diagnostics v_rows = row_count;

  update devices set last_seen_at = now() where id = v_dev.id;
  return json_build_object('elder_id', v_dev.elder_id, 'family_id', v_family, 'inserted', v_rows > 0, 'kind', 'event');
end $$;
