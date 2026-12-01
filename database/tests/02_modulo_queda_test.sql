-- Testes do módulo de queda. Falha (exit != 0) se qualquer asserção falhar.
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

-- Dados: família A (ana=responsável, lucas=cuidador, vera=visualização) e família B (bia)
insert into auth.users(id, raw_user_meta_data) values
 ('aaaaaaaa-0000-0000-0000-000000000001','{"name":"Ana"}'),('aaaaaaaa-0000-0000-0000-000000000002','{"name":"Lucas"}'),
 ('aaaaaaaa-0000-0000-0000-000000000003','{"name":"Vera"}'),('bbbbbbbb-0000-0000-0000-000000000001','{"name":"Bia"}');
insert into families(id,name,created_by) values
 ('fa000000-0000-0000-0000-00000000000a','Oliveira','aaaaaaaa-0000-0000-0000-000000000001'),
 ('fb000000-0000-0000-0000-00000000000b','Souza','bbbbbbbb-0000-0000-0000-000000000001');
insert into family_members values
 ('fa000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001','responsavel'),
 ('fa000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000002','cuidador'),
 ('fa000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000003','visualizacao'),
 ('fb000000-0000-0000-0000-00000000000b','bbbbbbbb-0000-0000-0000-000000000001','responsavel');
insert into elders(id,family_id,name,age) values
 ('e0000000-0000-0000-0000-00000000000a','fa000000-0000-0000-0000-00000000000a','Lúcia',74),
 ('e0000000-0000-0000-0000-00000000000b','fb000000-0000-0000-0000-00000000000b','Antônio',73);

create temp table ctx(k text primary key, v text);
grant all on ctx to authenticated, service_role;

-- ---------- CU10 / RF41: gerar código ----------
set role authenticated; set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
insert into ctx select 'code', (create_pairing_code('e0000000-0000-0000-0000-00000000000a')::jsonb)->>'code';
select pg_temp.ok((select v ~ '^[A-HJKMNP-Z2-9]{12}$' from ctx where k='code'), 'RF41: código tem 12 caracteres sem ambíguos');
select pg_temp.ok((select (create_pairing_code('e0000000-0000-0000-0000-00000000000a')::jsonb->>'expires_at')::timestamptz
                   between now()+interval '9 min 50 s' and now()+interval '10 min 5 s'), 'RF41: validade de 10 minutos');
update ctx set v = (select pairing_code from devices where elder_id='e0000000-0000-0000-0000-00000000000a' and token_hash is null) where k='code'; -- via service abaixo
reset role;
select pg_temp.ok((select count(*) = 1 from devices where elder_id='e0000000-0000-0000-0000-00000000000a' and token_hash is null),
  'só um código pendente por idoso (o anterior é descartado)');
update ctx set v = (select pairing_code from devices where elder_id='e0000000-0000-0000-0000-00000000000a') where k='code';

set role authenticated;
-- papéis: cuidador / visualização / outra família não geram código
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000002';
select pg_temp.raises($$select create_pairing_code('e0000000-0000-0000-0000-00000000000a')$$,'42501','cuidador não gera código');
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000003';
select pg_temp.raises($$select create_pairing_code('e0000000-0000-0000-0000-00000000000a')$$,'42501','visualização não gera código');
set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-000000000001';
select pg_temp.raises($$select create_pairing_code('e0000000-0000-0000-0000-00000000000a')$$,'42501','CT15: outra família não gera código');
-- credenciais do relógio nunca visíveis ao cliente (devices sem policy)
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
select pg_temp.ok((select count(*) = 0 from devices), 'cliente não lê a tabela devices (RLS sem policy)');
select pg_temp.raises($$select redeem_pairing_code('X','x')$$,'42501','cliente não chama redeem_pairing_code');
select pg_temp.raises($$select accept_watch_event('x',gen_random_uuid(),'teste',now(),null,null,null)$$,'42501','cliente não chama accept_watch_event');
reset role;

-- ---------- pareamento pelo relógio ----------
set role service_role;
select pg_temp.ok(redeem_pairing_code('ZZZZZZZZZZZZ', repeat('a',64)) is null, 'código inexistente retorna nulo');
select pg_temp.ok((select (redeem_pairing_code(
   substr(v,1,4)||' '||lower(substr(v,5,4))||' '||substr(v,9,4), repeat('a',64))::jsonb)->>'elder_name' = 'Lúcia' from ctx where k='code'),
   'resgata o código (aceita espaços e minúsculas) e devolve o nome do idoso');
select pg_temp.ok((select redeem_pairing_code(v, repeat('b',64)) is null from ctx where k='code'), 'RN07: código de uso único');
reset role;
select pg_temp.ok((select watch_linked from elders where id='e0000000-0000-0000-0000-00000000000a'), 'elders.watch_linked = true');

-- código expirado
set role authenticated; set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
select create_pairing_code('e0000000-0000-0000-0000-00000000000a');
reset role;
update devices set code_expires_at = now() - interval '1 second' where token_hash is null;
update ctx set v = (select pairing_code from devices where token_hash is null) where k='code';
set role service_role;
select pg_temp.ok((select redeem_pairing_code(v, repeat('c',64)) is null from ctx where k='code'),
  'RN07: código expirado não vale');
reset role;

-- ---------- evento do relógio (RF27, RN08, RF24) ----------
set role service_role;
select pg_temp.ok((accept_watch_event(repeat('a',64),'11111111-1111-1111-1111-111111111111','quedaPossivel',
   now() - interval '3 seconds', -8.05, -34.88, '{"bpm":72}')::jsonb)->>'inserted' = 'true', 'CT11: evento quedaPossivel gravado');
reset role;
select pg_temp.ok((select status='recebido' and received_at >= occurred_at and details->>'bpm'='72'
   from care_events where id='11111111-1111-1111-1111-111111111111'), 'RN08: status recebido e horários separados');
set role service_role;
select pg_temp.ok((accept_watch_event(repeat('a',64),'11111111-1111-1111-1111-111111111111','quedaPossivel',
   now(), null, null, null)::jsonb)->>'inserted' = 'false', 'CT18/RNF05: reenvio idempotente');
reset role;
select pg_temp.ok((select count(*)=1 from care_events where id='11111111-1111-1111-1111-111111111111'), 'sem duplicata');
set role service_role;
select pg_temp.ok(accept_watch_event(repeat('z',64),gen_random_uuid(),'teste',now(),null,null,null) is null, 'token desconhecido é rejeitado');
select pg_temp.raises($$select accept_watch_event(repeat('a',64),gen_random_uuid(),'xpto',now(),null,null,null)$$,'22023','tipo desconhecido é recusado');
select pg_temp.raises($$select accept_watch_event(repeat('a',64),gen_random_uuid(),'teste',now(),99,0,null)$$,'23514','latitude inválida é recusada');
select accept_watch_event(repeat('a',64),'22222222-2222-2222-2222-222222222222','teste', now() + interval '1 day', null,null,null);
reset role;
select pg_temp.ok((select occurred_at <= now() from care_events where id='22222222-2222-2222-2222-222222222222'), 'relógio adiantado não gera horário futuro');

-- ---------- RLS: família B não vê eventos da A (CT15) ----------
set role authenticated; set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-000000000001';
select pg_temp.ok((select count(*)=0 from care_events), 'CT15: família B vê zero eventos da A');
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000003';
select pg_temp.ok((select count(*)>=1 from care_events), 'visualização lê eventos da própria família');
reset role;

-- ---------- transições de estado ----------
set role authenticated; set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000002';
select pg_temp.raises($$update care_events set status='verificado' where id='11111111-1111-1111-1111-111111111111'$$,'23514','verificado exige verified_by/at');
update care_events set status='verificado', verified_by='aaaaaaaa-0000-0000-0000-000000000002', verified_at=now()
 where id='11111111-1111-1111-1111-111111111111';
select pg_temp.ok((select status='verificado' from care_events where id='11111111-1111-1111-1111-111111111111'), 'CT10: cuidador marca verificado');
select pg_temp.raises($$update care_events set status='recebido' where id='11111111-1111-1111-1111-111111111111'$$,'23514','não volta de verificado');
select pg_temp.raises($$update care_events set type='sos' where id='11111111-1111-1111-1111-111111111111'$$,'23514','tipo imutável');
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000003';
update care_events set status='verificado', verified_by='aaaaaaaa-0000-0000-0000-000000000003', verified_at=now()
 where id='22222222-2222-2222-2222-222222222222';
select pg_temp.ok((select status='recebido' from care_events where id='22222222-2222-2222-2222-222222222222'), 'visualização não verifica (RLS)');
reset role;

-- ---------- novo relógio revoga o anterior (RF42) e desvincular (S36) ----------
set role authenticated; set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
select create_pairing_code('e0000000-0000-0000-0000-00000000000a');
reset role;
update ctx set v = (select pairing_code from devices where token_hash is null and pairing_code is not null) where k='code';
set role service_role;
select redeem_pairing_code(v, repeat('d',64)) from ctx where k='code';
select pg_temp.ok(accept_watch_event(repeat('a',64),gen_random_uuid(),'teste',now(),null,null,null) is null, 'RF42: relógio antigo revogado');
select pg_temp.ok(accept_watch_event(repeat('d',64),gen_random_uuid(),'teste',now(),null,null,null) is not null, 'relógio novo aceito');
reset role;
set role authenticated; set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000002';
select pg_temp.raises($$select unlink_watch('e0000000-0000-0000-0000-00000000000a')$$,'42501','cuidador não desvincula');
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
select unlink_watch('e0000000-0000-0000-0000-00000000000a');
reset role;
select pg_temp.ok(not (select watch_linked from elders where id='e0000000-0000-0000-0000-00000000000a'), 'desvincular: watch_linked=false');
set role service_role;
select pg_temp.ok(accept_watch_event(repeat('d',64),gen_random_uuid(),'teste',now(),null,null,null) is null, 'desvinculado: novos envios bloqueados');
reset role;
select pg_temp.ok((select count(*) >= 3 from care_events where elder_id='e0000000-0000-0000-0000-00000000000a'), 'histórico preservado após desvincular');
select pg_temp.ok((select count(*) >= 3 from audit_log where action in ('pairing_code_created','watch_linked','watch_unlinked')), 'auditoria registrada');
\echo TODOS OS TESTES PASSARAM
