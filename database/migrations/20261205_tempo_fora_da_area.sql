-- =====================================================================
-- CuidaTech · Tempo fora da área antes de avisar (configurável por área)
-- O relógio só dispara "saiu da área" depois que a pessoa fica fora por este tempo (minutos).
-- A conferência acontece a cada ~3 min, então o aviso pode chegar até ~3 min depois do limite.
-- =====================================================================
alter table public.geofences
  add column if not exists grace_min int not null default 5 check (grace_min between 1 and 120);

create or replace function public.watch_geofences(p_token_hash text) returns json
language plpgsql security definer set search_path = public as $$
declare v_dev devices%rowtype;
begin
  select * into v_dev from devices where token_hash = p_token_hash and not revoked;
  if not found then return null; end if;
  update devices set last_seen_at = now() where id = v_dev.id;
  return coalesce((
    select json_agg(json_build_object('id', g.id, 'name', g.name, 'lat', g.center_lat, 'lng', g.center_lng,
                                      'radius', g.radius_m, 'grace', g.grace_min))
    from geofences g
    where g.elder_id = v_dev.elder_id and g.active and g.authorized_at is not null
  ), '[]'::json);
end $$;
revoke all on function public.watch_geofences(text) from public, anon, authenticated;
grant execute on function public.watch_geofences(text) to service_role;
