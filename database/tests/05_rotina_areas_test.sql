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

insert into auth.users(id, raw_user_meta_data) values
 ('e0000000-0000-0000-0000-0000000000a1','{"name":"Resp"}'),('e0000000-0000-0000-0000-0000000000a2','{"name":"Visu"}'),
 ('e0000000-0000-0000-0000-0000000000a3','{"name":"Fora"}');
insert into families(id,name,created_by) values ('fa222222-0000-0000-0000-000000000000','G','e0000000-0000-0000-0000-0000000000a1');
insert into family_members values
 ('fa222222-0000-0000-0000-000000000000','e0000000-0000-0000-0000-0000000000a1','responsavel'),
 ('fa222222-0000-0000-0000-000000000000','e0000000-0000-0000-0000-0000000000a2','visualizacao');
insert into elders(id,family_id,name,age) values ('e2222222-0000-0000-0000-000000000000','fa222222-0000-0000-0000-000000000000','Seu Jorge',77);
insert into devices(elder_id, token_hash) values ('e2222222-0000-0000-0000-000000000000', repeat('9',64));

-- ---------- rotina ----------
set role authenticated; set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a1';
insert into routine_items(id, elder_id, title, time) values ('b2222222-0000-0000-0000-000000000000','e2222222-0000-0000-0000-000000000000','Caminhar 20 min','07:00');
insert into routine_logs(routine_id, done) values ('b2222222-0000-0000-0000-000000000000', true);
select pg_temp.ok((select count(*)=1 from routine_logs), 'responsável registra a rotina');
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a2';
select pg_temp.ok((select count(*)=1 from routine_logs), 'visualização lê a rotina');
select pg_temp.raises($$insert into routine_logs(routine_id, done) values ('b2222222-0000-0000-0000-000000000000', false)$$,'42501','visualização não registra rotina');
select pg_temp.raises($$insert into routine_items(elder_id,title,time) values ('e2222222-0000-0000-0000-000000000000','X','08:00')$$,'42501','visualização não cria item de rotina');
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a3';
select pg_temp.ok((select count(*)=0 from routine_logs) and (select count(*)=0 from routine_items), 'estranho não vê a rotina');

-- ---------- área combinada ----------
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a1';
insert into geofences(elder_id,name,center_lat,center_lng,radius_m,authorized_at) values
  ('e2222222-0000-0000-0000-000000000000','Casa',-8.0476,-34.8770,300, now());
insert into geofences(elder_id,name,center_lat,center_lng,radius_m,authorized_at) values
  ('e2222222-0000-0000-0000-000000000000','Sem consentimento',-8.05,-34.88,300, null);
insert into geofences(elder_id,name,center_lat,center_lng,radius_m,authorized_at,active) values
  ('e2222222-0000-0000-0000-000000000000','Desligada',-8.06,-34.89,300, now(), false);
select pg_temp.raises($$insert into geofences(elder_id,name,center_lat,center_lng,radius_m) values ('e2222222-0000-0000-0000-000000000000','Pequena',-8,-34,10)$$,'23514','raio mínimo de 50 m');
select pg_temp.raises($$insert into geofences(elder_id,name,center_lat,center_lng,radius_m) values ('e2222222-0000-0000-0000-000000000000','Longe',95,-34,100)$$,'23514','latitude inválida');
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a2';
select pg_temp.raises($$insert into geofences(elder_id,name,center_lat,center_lng,radius_m) values ('e2222222-0000-0000-0000-000000000000','V',-8,-34,100)$$,'42501','visualização não cria área');
select pg_temp.ok((select count(*)=3 from geofences), 'visualização lê as áreas');
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a3';
select pg_temp.ok((select count(*)=0 from geofences), 'estranho não vê áreas');
reset role;

-- o relógio recebe só as ativas e combinadas
set role service_role;
select pg_temp.ok(watch_geofences(repeat('9',64))::jsonb @> '[{"name":"Casa","radius":300}]'::jsonb
                  and jsonb_array_length(watch_geofences(repeat('9',64))::jsonb) = 1, 'relógio recebe só área ativa e combinada');
select pg_temp.ok(watch_geofences(repeat('0',64)) is null, 'token inválido não recebe áreas');
select pg_temp.ok((accept_watch_event(repeat('9',64), gen_random_uuid(), 'foraArea', now(), -8.06, -34.9, '{"area":"Casa","distM":420}')::jsonb)->>'inserted' = 'true', 'relógio envia foraArea');
reset role;
set role authenticated; set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a1';
select pg_temp.raises($$select watch_geofences(repeat('9',64))$$,'42501','cliente não chama watch_geofences');
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at) values ('e2222222-0000-0000-0000-000000000000','foraArea', now())$$,'42501','celular continua sem forjar foraArea');

-- ---------- relatório ----------
select log_report_export('e2222222-0000-0000-0000-000000000000', 30);
set request.jwt.claim.sub = 'e0000000-0000-0000-0000-0000000000a3';
select pg_temp.raises($$select log_report_export('e2222222-0000-0000-0000-000000000000', 30)$$,'42501','estranho não exporta');
reset role;
select pg_temp.ok((select count(*)=1 from audit_log where action='report_exported_30d'), 'exportação auditada');
\echo ROTINA/AREAS/RELATORIO: TODOS OS TESTES PASSARAM
