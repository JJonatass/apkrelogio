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

create or replace function pg_temp.affected(sql text) returns int language plpgsql as $$
declare n int; begin execute sql; get diagnostics n = row_count; return n; end $$;

insert into auth.users(id, raw_user_meta_data) values
 ('d0000000-0000-0000-0000-00000000000a','{"name":"Resp"}'),('d0000000-0000-0000-0000-00000000000b','{"name":"Cuid"}'),
 ('d0000000-0000-0000-0000-00000000000c','{"name":"Visu"}'),('d0000000-0000-0000-0000-00000000000d','{"name":"Estranho"}');
insert into families(id,name,created_by) values ('fa111111-0000-0000-0000-000000000000','F','d0000000-0000-0000-0000-00000000000a');
insert into family_members values
 ('fa111111-0000-0000-0000-000000000000','d0000000-0000-0000-0000-00000000000a','responsavel'),
 ('fa111111-0000-0000-0000-000000000000','d0000000-0000-0000-0000-00000000000b','cuidador'),
 ('fa111111-0000-0000-0000-000000000000','d0000000-0000-0000-0000-00000000000c','visualizacao');
insert into elders(id,family_id,name,age) values ('e1111111-0000-0000-0000-000000000000','fa111111-0000-0000-0000-000000000000','Dona Rosa',80);
insert into medications(id,elder_id,name,dose,time) values ('a1111111-0000-0000-0000-000000000000','e1111111-0000-0000-0000-000000000000','Losartana','50 mg','08:00');

-- ---------- remédios ----------
set role authenticated; set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
insert into medication_logs(medication_id, taken) values ('a1111111-0000-0000-0000-000000000000', true);
select pg_temp.ok((select count(*)=1 from medication_logs), 'cuidador registra remédio');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000c';
select pg_temp.ok((select count(*)=1 from medication_logs), 'visualização lê registros');
select pg_temp.raises($$insert into medication_logs(medication_id, taken) values ('a1111111-0000-0000-0000-000000000000', true)$$,'42501','visualização não registra remédio');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000d';
select pg_temp.ok((select count(*)=0 from medication_logs), 'estranho não lê registros');
select pg_temp.ok((select count(*)=0 from medications), 'estranho não lê remédios');
select pg_temp.raises($$insert into medication_logs(medication_id, taken) values ('a1111111-0000-0000-0000-000000000000', true)$$,'42501','estranho não registra remédio');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
select pg_temp.ok(pg_temp.affected($$update medications set stock_days = 5 where id='a1111111-0000-0000-0000-000000000000'$$) = 1, 'cuidador edita remédio');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000c';
select pg_temp.ok(pg_temp.affected($$update medications set stock_days = 1 where id='a1111111-0000-0000-0000-000000000000'$$) = 0, 'visualização não edita remédio');

-- ---------- eventos criados pelo celular ----------
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
insert into care_events(elder_id,type,occurred_at) values ('e1111111-0000-0000-0000-000000000000','sos', now());
select pg_temp.ok((select count(*)=1 from care_events where type='sos' and status='recebido'), 'membro cria SOS pelo celular');
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at) values ('e1111111-0000-0000-0000-000000000000','quedaPossivel', now())$$,'42501','celular não forja queda');
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at) values ('e1111111-0000-0000-0000-000000000000','foraArea', now())$$,'42501','celular não forja foraArea');
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at,status) values ('e1111111-0000-0000-0000-000000000000','sos', now(),'verificado')$$,'42501','celular não cria já verificado');
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at) values ('e1111111-0000-0000-0000-000000000000','sos', now() + interval '1 day')$$,'42501','horário futuro recusado');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000d';
select pg_temp.raises($$insert into care_events(elder_id,type,occurred_at) values ('e1111111-0000-0000-0000-000000000000','sos', now())$$,'42501','estranho não cria evento');

-- ---------- contatos ----------
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
insert into contacts(elder_id,name,relation,phone) values ('e1111111-0000-0000-0000-000000000000','Filha','Filha','81999990000');
select pg_temp.raises($$insert into contacts(elder_id,name,relation,phone) values ('e1111111-0000-0000-0000-000000000000','X','Y','123')$$,'23514','telefone inválido recusado');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000c';
select pg_temp.raises($$insert into contacts(elder_id,name,relation,phone) values ('e1111111-0000-0000-0000-000000000000','Z','Y','81999990001')$$,'42501','visualização não cadastra contato');
select pg_temp.ok((select count(*)=1 from contacts), 'visualização lê contatos');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
do $$ begin for i in 2..10 loop insert into contacts(elder_id,name,relation,phone) values ('e1111111-0000-0000-0000-000000000000','C'||i,'R','8199999000'||(i-1)); end loop; end $$;
select pg_temp.raises($$insert into contacts(elder_id,name,relation,phone) values ('e1111111-0000-0000-0000-000000000000','C11','R','81999991111')$$,'23514','limite de 10 contatos');

-- ---------- sinais vitais ----------
insert into vitals(elder_id,kind,value,value2) values ('e1111111-0000-0000-0000-000000000000','pressao',120,80);
select pg_temp.raises($$insert into vitals(elder_id,kind,value) values ('e1111111-0000-0000-0000-000000000000','temperatura',36)$$,'23514','tipo de sinal inválido');
select pg_temp.raises($$insert into vitals(elder_id,kind,value) values ('e1111111-0000-0000-0000-000000000000','peso',-3)$$,'23514','valor negativo recusado');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000c';
select pg_temp.raises($$insert into vitals(elder_id,kind,value) values ('e1111111-0000-0000-0000-000000000000','peso',70)$$,'42501','visualização não registra sinal');
select pg_temp.ok((select count(*)=1 from vitals), 'visualização lê sinais');
set request.jwt.claim.sub = 'd0000000-0000-0000-0000-00000000000b';
select pg_temp.ok(pg_temp.affected($$delete from vitals$$) = 1, 'cuidador apaga registro errado');

-- ---------- ficha ----------
select pg_temp.ok(pg_temp.affected($$update elders set blood_type='O+', allergies=array['dipirona'], conditions=array['hipertensão'], notes='usa bengala'$$) = 1, 'cuidador atualiza a ficha');
select pg_temp.raises($$update elders set blood_type='Z+'$$,'23514','tipo sanguíneo inválido');
reset role;
\echo TELAS: TODOS OS TESTES PASSARAM
