\set ON_ERROR_STOP on
create or replace function pg_temp.ok(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'FALHOU: %', msg; end if; raise notice 'ok  %', msg; end $$;
create or replace function pg_temp.raises(sql text, code text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then
    if sqlstate = code then raise notice 'ok  %', msg; return; end if;
    raise exception 'FALHOU: % (esperado %, veio % %)', msg, code, sqlstate, sqlerrm;
  end;
  raise exception 'FALHOU: % (não levantou erro)', msg;
end $$;

insert into auth.users(id, raw_user_meta_data) values ('e0000000-0000-0000-0000-0000000000c1','{"name":"Resp"}');
insert into families(id,name,created_by) values ('fa444444-0000-0000-0000-000000000000','T','e0000000-0000-0000-0000-0000000000c1');
insert into elders(id,family_id,name,age) values ('e4444444-0000-0000-0000-000000000000','fa444444-0000-0000-0000-000000000000','Seu Ze',80);
insert into devices(elder_id, token_hash) values ('e4444444-0000-0000-0000-000000000000', repeat('4',64));
insert into geofences(id,elder_id,name,center_lat,center_lng,radius_m,authorized_at) values
  ('a4444444-0000-0000-0000-000000000001','e4444444-0000-0000-0000-000000000000','Padrao',-8,-34,300,now());
insert into geofences(id,elder_id,name,center_lat,center_lng,radius_m,authorized_at,grace_min) values
  ('a4444444-0000-0000-0000-000000000002','e4444444-0000-0000-0000-000000000000','Longa',-8,-34,300,now(),30);

select pg_temp.ok((select grace_min = 5 from geofences where name='Padrao'), 'tempo padrão é 5 min');
select pg_temp.ok(watch_geofences(repeat('4',64))::jsonb @> '[{"name":"Padrao","grace":5},{"name":"Longa","grace":30}]'::jsonb, 'relógio recebe o tempo de cada área');
select pg_temp.raises($$insert into geofences(elder_id,name,center_lat,center_lng,radius_m,grace_min) values ('e4444444-0000-0000-0000-000000000000','X',-8,-34,100,0)$$, '23514', 'tempo mínimo de 1 min');
select pg_temp.raises($$insert into geofences(elder_id,name,center_lat,center_lng,radius_m,grace_min) values ('e4444444-0000-0000-0000-000000000000','X',-8,-34,100,121)$$, '23514', 'tempo máximo de 120 min');
\echo 'TEMPO FORA DA AREA: TODOS OS TESTES PASSARAM'
