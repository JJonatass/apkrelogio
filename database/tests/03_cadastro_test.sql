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
create temp table ctx(k text primary key, v text);
grant all on ctx to authenticated;

-- Cadastro sem nome não pode derrubar o signup (correção do gatilho do Anexo B)
insert into auth.users(id) values ('c0000000-0000-0000-0000-00000000000a');
select pg_temp.ok((select name = 'Usuário' from profiles where id='c0000000-0000-0000-0000-00000000000a'), 'cadastro sem nome gera perfil');
insert into auth.users(id, raw_user_meta_data) values
  ('c0000000-0000-0000-0000-00000000000b','{"name":"Marina"}'),
  ('c0000000-0000-0000-0000-00000000000c','{"name":"Paulo"}'),
  ('c0000000-0000-0000-0000-00000000000d','{"name":"Rita"}');

-- Marina cria a família e vira responsável
set role authenticated; set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000b';
insert into ctx select 'fam', create_family('  Silva  ')::text;
select pg_temp.ok((select count(*)=1 from families where name='Silva'), 'família criada com nome aparado');
select pg_temp.ok((select role='responsavel' from family_members where user_id='c0000000-0000-0000-0000-00000000000b'), 'criador é responsável');
select pg_temp.raises($$select create_family('')$$,'22023','nome vazio recusado');

-- Convite
insert into ctx select 'code', (create_invite((select v::uuid from ctx where k='fam'), 'cuidador')::jsonb)->>'code';
select pg_temp.ok((select v ~ '^[A-HJKMNP-Z2-9]{8}$' from ctx where k='code'), 'convite de 8 caracteres sem ambíguos');
select pg_temp.raises($$select create_invite((select v::uuid from ctx where k='fam'), 'responsavel')$$,'22023','não se convida como responsável');
select pg_temp.raises($$select create_invite((select v::uuid from ctx where k='fam'), 'xis')$$,'22023','papel inválido');
select pg_temp.ok((select count(*)=0 from invites), 'cliente não lê a tabela invites');

-- Paulo aceita; segunda tentativa (Rita) falha: uso único
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000c';
select pg_temp.raises($$select create_invite((select v::uuid from ctx where k='fam'), 'cuidador')$$,'42501','sem ser membro não convida');
select pg_temp.ok(accept_invite(lower((select v from ctx where k='code'))) = (select v::uuid from ctx where k='fam'), 'aceita (minúsculas) e devolve a família');
select pg_temp.ok((select role='cuidador' from family_members where user_id='c0000000-0000-0000-0000-00000000000c'), 'entra como cuidador');
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000d';
select pg_temp.raises($$select accept_invite((select v from ctx where k='code'))$$,'P0002','convite de uso único');
select pg_temp.raises($$select accept_invite('NAOEXIST')$$,'P0002','convite inexistente');
select pg_temp.ok((select count(*)=0 from families), 'quem não é membro não vê a família');

-- Cuidador não convida nem remove; vê membros com nome
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000c';
select pg_temp.raises($$select create_invite((select v::uuid from ctx where k='fam'), 'cuidador')$$,'42501','cuidador não convida');
select pg_temp.raises($$select remove_member((select v::uuid from ctx where k='fam'), 'c0000000-0000-0000-0000-00000000000b')$$,'42501','cuidador não remove o responsável');
select pg_temp.ok((select count(*)=2 and bool_or(name='Marina') from list_members((select v::uuid from ctx where k='fam'))), 'lista de membros com nomes');
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000d';
select pg_temp.raises($$select * from list_members((select v::uuid from ctx where k='fam'))$$,'42501','estranho não lista membros');

-- Convite expirado
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000b';
insert into ctx select 'code2', (create_invite((select v::uuid from ctx where k='fam'), 'visualizacao')::jsonb)->>'code';
reset role;
update invites set expires_at = now() - interval '1 second' where code = (select v from ctx where k='code2');
set role authenticated; set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000d';
select pg_temp.raises($$select accept_invite((select v from ctx where k='code2'))$$,'P0002','convite expirado');

-- Remoções
set request.jwt.claim.sub = 'c0000000-0000-0000-0000-00000000000b';
select pg_temp.raises($$select remove_member((select v::uuid from ctx where k='fam'), 'c0000000-0000-0000-0000-00000000000b')$$,'23514','último responsável não sai');
select remove_member((select v::uuid from ctx where k='fam'), 'c0000000-0000-0000-0000-00000000000c');
select pg_temp.ok((select count(*)=1 from family_members where family_id=(select v::uuid from ctx where k='fam')), 'responsável removeu o cuidador');
reset role;
select pg_temp.ok((select count(*) >= 4 from audit_log where action in ('family_created','invite_created','invite_accepted','member_removed')), 'auditoria registrada');
\echo CADASTRO: TODOS OS TESTES PASSARAM
