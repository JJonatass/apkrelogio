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

insert into auth.users(id, raw_user_meta_data) values ('e0000000-0000-0000-0000-0000000000b1','{"name":"Resp"}');
insert into families(id,name,created_by) values ('fa333333-0000-0000-0000-000000000000','H','e0000000-0000-0000-0000-0000000000b1');
insert into family_members values ('fa333333-0000-0000-0000-000000000000','e0000000-0000-0000-0000-0000000000b1','responsavel');
insert into elders(id,family_id,name,age) values
  ('e3333333-0000-0000-0000-000000000000','fa333333-0000-0000-0000-000000000000','Dona Rita',80),
  ('e3333334-0000-0000-0000-000000000000','fa333333-0000-0000-0000-000000000000','Outro',70);
insert into devices(elder_id, token_hash) values ('e3333333-0000-0000-0000-000000000000', repeat('7',64));
insert into medications(id,elder_id,name,dose,time) values
  ('c3333333-0000-0000-0000-000000000001','e3333333-0000-0000-0000-000000000000','Losartana','50 mg','08:00'),
  ('c3333333-0000-0000-0000-000000000002','e3333333-0000-0000-0000-000000000000','Metformina','850 mg','20:00'),
  ('c3333334-0000-0000-0000-000000000001','e3333334-0000-0000-0000-000000000000','Alheio','1 cp','09:00');
insert into routine_items(id,elder_id,title,time) values
  ('d3333333-0000-0000-0000-000000000001','e3333333-0000-0000-0000-000000000000','Caminhar 20 min','07:00');

-- agenda
select pg_temp.ok(public.watch_agenda(repeat('7',64)) is not null, 'token válido recebe a agenda');
select pg_temp.ok(public.watch_agenda(repeat('0',64)) is null, 'token inválido não recebe agenda');
select pg_temp.ok(json_array_length(public.watch_agenda(repeat('7',64)) -> 'meds') = 2, 'só os remédios do idoso do dispositivo');
select pg_temp.ok((public.watch_agenda(repeat('7',64)) -> 'meds' -> 0 ->> 'time') = '08:00', 'ordenados por horário, formato HH:MM');
select pg_temp.ok((public.watch_agenda(repeat('7',64)) -> 'meds' -> 0 ->> 'done') = 'false', 'remédio começa como não tomado');

-- tomei
select pg_temp.ok((public.accept_watch_event(repeat('7',64), 'f3333333-0000-0000-0000-000000000001', 'tomeiRemedio', now(), null, null,
   '{"item_id":"c3333333-0000-0000-0000-000000000001"}'::jsonb) ->> 'inserted') = 'true', 'tomei grava o registro');
select pg_temp.ok((select count(*)=1 from medication_logs where medication_id='c3333333-0000-0000-0000-000000000001' and taken), 'registro em medication_logs');
select pg_temp.ok((public.accept_watch_event(repeat('7',64), 'f3333333-0000-0000-0000-000000000001', 'tomeiRemedio', now(), null, null,
   '{"item_id":"c3333333-0000-0000-0000-000000000001"}'::jsonb) ->> 'inserted') = 'false', 'reenvio com o mesmo id não duplica (RNF05)');
select pg_temp.ok((select count(*)=1 from medication_logs where medication_id='c3333333-0000-0000-0000-000000000001'), 'continua um registro só');
select pg_temp.ok((public.watch_agenda(repeat('7',64)) -> 'meds' -> 0 ->> 'done') = 'true', 'agenda passa a mostrar tomado');
select pg_temp.ok((select count(*)=0 from care_events where elder_id='e3333333-0000-0000-0000-000000000000'), 'tomei não vira evento de cuidado (sem push)');
select pg_temp.ok((public.accept_watch_event(repeat('7',64), 'f3333333-0000-0000-0000-000000000001', 'tomeiRemedio', now(), null, null,
   '{"item_id":"c3333333-0000-0000-0000-000000000001"}'::jsonb) ->> 'kind') = 'log', 'resposta indica que é registro');

-- rotina
select pg_temp.ok((public.accept_watch_event(repeat('7',64), 'f3333333-0000-0000-0000-000000000002', 'rotinaFeita', now(), null, null,
   '{"item_id":"d3333333-0000-0000-0000-000000000001"}'::jsonb) ->> 'inserted') = 'true', 'rotina feita grava o registro');
select pg_temp.ok((public.watch_agenda(repeat('7',64)) -> 'routine' -> 0 ->> 'done') = 'true', 'agenda mostra rotina feita');

-- segurança
select pg_temp.raises($$select public.accept_watch_event(repeat('7',64), gen_random_uuid(), 'tomeiRemedio', now(), null, null,
   '{"item_id":"c3333334-0000-0000-0000-000000000001"}'::jsonb)$$, '22023', 'não registra remédio de outro idoso');
select pg_temp.raises($$select public.accept_watch_event(repeat('7',64), gen_random_uuid(), 'tomeiRemedio', now(), null, null, '{"item_id":"xx"}'::jsonb)$$, '22023', 'item_id inválido é recusado');
select pg_temp.raises($$select public.accept_watch_event(repeat('7',64), gen_random_uuid(), 'tomeiRemedio', now(), null, null, null)$$, '22023', 'sem item_id é recusado');
select pg_temp.ok(public.accept_watch_event(repeat('0',64), gen_random_uuid(), 'tomeiRemedio', now(), null, null,
   '{"item_id":"c3333333-0000-0000-0000-000000000002"}'::jsonb) is null, 'token inválido não grava');
select pg_temp.ok((select count(*)=0 from medication_logs where medication_id='c3333333-0000-0000-0000-000000000002'), 'nada foi gravado por token inválido');
-- tipos antigos continuam funcionando
select pg_temp.ok((public.accept_watch_event(repeat('7',64), gen_random_uuid(), 'sos', now(), null, null, null) ->> 'kind') = 'event', 'SOS continua virando evento');
select pg_temp.raises($$select public.accept_watch_event(repeat('7',64), gen_random_uuid(), 'xpto', now(), null, null, null)$$, '22023', 'tipo desconhecido continua recusado');
-- horário futuro não vale
select public.accept_watch_event(repeat('7',64), 'f3333333-0000-0000-0000-000000000009', 'tomeiRemedio', now() + interval '2 days', null, null,
   '{"item_id":"c3333333-0000-0000-0000-000000000002"}'::jsonb);
select pg_temp.ok((select logged_at <= now() from medication_logs where id='f3333333-0000-0000-0000-000000000009'), 'relógio adiantado não cria registro no futuro');
\echo 'AGENDA NO RELOGIO: TODOS OS TESTES PASSARAM'
