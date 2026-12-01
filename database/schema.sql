-- =====================================================================
-- CuidaTech · database/schema.sql — transcrito do Anexo B da ficha técnica v0.3.
-- Rode PRIMEIRO no SQL Editor do Supabase; depois as migrações em supabase/migrations
-- (ou database/migrations) na ordem da data. Não altere a estrutura aqui: mudanças vão em migração.
-- =====================================================================
create extension if not exists "pgcrypto";

-- 1) PERFIS (1:1 com auth.users) -------------------------------------
create table public.profiles (
   id uuid primary key references auth.users(id) on delete cascade,
   name text not null check (char_length(name) between 1 and 80),
   plan text not null default 'free' check (plan in ('free','premium')),
   lgpd_consent_at timestamptz,
   created_at timestamptz not null default now()
);

-- 2) FAMÍLIAS e MEMBROS (papéis: responsável, cuidador, visualização) --
create table public.families (
   id uuid primary key default gen_random_uuid(),
   name text not null check (char_length(name) between 1 and 80),
   created_by uuid not null references public.profiles(id),
   created_at timestamptz not null default now()
);

create table public.family_members (
   family_id uuid not null references public.families(id) on delete cascade,
   user_id uuid not null references public.profiles(id) on delete cascade,
   role text not null check (role in ('responsavel','cuidador','visualizacao')),
   primary key (family_id, user_id)
);

create table public.invites (           -- código de uso único, validade 7 dias
   code text primary key,
   family_id uuid not null references public.families(id) on delete cascade,
   role text not null default 'cuidador',
   expires_at timestamptz not null default now() + interval '7 days',
   used_by uuid references public.profiles(id)
);

-- 3) IDOSOS e FICHA MÉDICA -------------------------------------------
create table public.elders (
   id uuid primary key default gen_random_uuid(),
   family_id uuid not null references public.families(id) on delete cascade,
   name text not null check (char_length(name) between 1 and 80),
   age int not null check (age between 0 and 120),
   birth_date date,
   notes text default '',
   blood_type text check (blood_type in ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
   allergies text[] default '{}',
   conditions text[] default '{}',
   insurer text default '',            -- Premium
   insurance_card text default '',     -- Premium
   watch_linked boolean not null default false,
   authorized_at timestamptz,          -- consentimento do idoso/responsável
   created_at timestamptz not null default now()
);
-- CPF/RG ficam em tabela separada (dado sensível, acesso restrito)
create table public.elder_documents (
   elder_id uuid primary key references public.elders(id) on delete cascade,
   cpf_encrypted bytea,                -- criptografar com pgcrypto/Vault
   rg_encrypted bytea
);

create table public.contacts (
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   name text not null, relation text not null,
   phone text not null check (phone ~ '^\d{10,11}$'),
   lives_nearby boolean not null default false,
   priority int not null default 0
);

-- 4) REMÉDIOS e REGISTROS --------------------------------------------
create table public.medications (
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   name text not null, dose text not null, time time not null,
   stock_days int default 30, taken_today boolean default false
);
create table public.medication_logs (
   id uuid primary key default gen_random_uuid(),
   medication_id uuid not null references public.medications(id) on delete cascade,

  taken boolean not null, logged_at timestamptz not null default now()
);

create table public.vitals (
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   kind text not null check (kind in ('pressao','glicose','batimentos','peso','agua')),
   value numeric not null check (value > 0 and value < 10000),
   value2 numeric,
   measured_at timestamptz not null default now()
);
create index on public.vitals (elder_id, kind, measured_at desc);

-- 5) EVENTOS (SOS, perdido, estou bem, queda, teste) -----------------
-- occurred_at = horário do relógio; received_at = horário do servidor (separados).
create table public.care_events (
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   type text not null check (type in ('sos','perdido','estouBem','quedaPossivel','teste','foraArea')),
   status text not null default 'recebido' check (status in ('naFila','recebido','verificado')),
   occurred_at timestamptz not null,
   received_at timestamptz not null default now(),
   lat double precision check (lat between -90 and 90),
   lng double precision check (lng between -180 and 180),
   verified_by uuid references public.profiles(id),
   verified_at timestamptz
);
create index on public.care_events (elder_id, occurred_at desc);

create table public.devices (           -- relógio vinculado por código (10 min, uso único)
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   pairing_code text, code_expires_at timestamptz,
   token_hash text, revoked boolean not null default false
);

create table public.audit_log (          -- trilha de auditoria (LGPD: quem acessou o quê)
   id bigserial primary key,
   user_id uuid, action text not null, entity text, entity_id uuid,
   at timestamptz not null default now()
);

-- =====================================================================
-- SEGURANÇA: Row Level Security — cada usuário só vê a SUA família
-- =====================================================================
alter table public.profiles        enable row level security;
alter table public.families        enable row level security;
alter table public.family_members enable row level security;
alter table public.invites         enable row level security;
alter table public.elders          enable row level security;
alter table public.elder_documents enable row level security;
alter table public.contacts        enable row level security;
alter table public.medications     enable row level security;
alter table public.medication_logs enable row level security;
alter table public.vitals          enable row level security;
alter table public.care_events     enable row level security;
alter table public.devices         enable row level security;
alter table public.audit_log       enable row level security;

create or replace function public.is_member(fid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from family_members where family_id = fid and user_id = auth.uid());
$$;
create or replace function public.can_write(fid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from family_members
    where family_id = fid and user_id = auth.uid() and role in ('responsavel','cuidador'));
$$;
create or replace function public.family_of_elder(eid uuid) returns uuid
language sql security definer stable set search_path = public as $$
  select family_id from elders where id = eid;
$$;

create policy "perfil próprio" on public.profiles
  for select using (id = auth.uid());
create policy "perfil próprio update" on public.profiles
  for update using (id = auth.uid())
  with check (id = auth.uid() and plan = (select plan from public.profiles where id = auth.uid()));
  -- o cliente NÃO pode mudar o próprio plano: somente service_role (webhook da loja)

create policy "membros veem família" on public.families for select using (is_member(id));
create policy "criar família" on public.families for insert with check (created_by = auth.uid());
create policy "ver membros" on public.family_members for select using (is_member(family_id));

create policy "ver idosos" on public.elders for select using (is_member(family_id));
create policy "gravar idosos" on public.elders for all
  using (can_write(family_id)) with check (can_write(family_id));
create policy "ver contatos" on public.contacts for select using (is_member(family_of_elder(elder_id)));

create policy "gravar contatos" on public.contacts for all
  using (can_write(family_of_elder(elder_id))) with check (can_write(family_of_elder(elder_id)));

create policy "ver remédios" on public.medications for select using (is_member(family_of_elder(elder_id)));
create policy "gravar remédios" on public.medications for all
  using (can_write(family_of_elder(elder_id))) with check (can_write(family_of_elder(elder_id)));
create policy "logs remédios" on public.medication_logs for all
  using (is_member(family_of_elder((select elder_id from medications m where m.id = medication_id))));

create policy "ver sinais" on public.vitals for select using (is_member(family_of_elder(elder_id)));
create policy "gravar sinais" on public.vitals for insert with check (can_write(family_of_elder(elder_id)));

create policy "ver eventos" on public.care_events for select using (is_member(family_of_elder(elder_id)));
create policy "criar eventos" on public.care_events for insert with check (is_member(family_of_elder(elder_id)));
create policy "verificar eventos" on public.care_events for update
  using (can_write(family_of_elder(elder_id)));

-- elder_documents, devices, invites, audit_log: sem policy = ninguém acessa pelo cliente
-- (somente service_role / Edge Functions).

-- Cria o perfil automaticamente ao registrar
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, name, lgpd_consent_at)
  values (new.id, coalesce(new.raw_user_meta_data->>'name',''), now());
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- =====================================================================
-- v0.2 · Tabelas adicionais (assinatura, área combinada, rotina, push)
-- =====================================================================
create table public.subscriptions (      -- preenchida SOMENTE por webhook das lojas (service_role)
   id uuid primary key default gen_random_uuid(),
   user_id uuid not null references public.profiles(id) on delete cascade,
   plan text not null check (plan in ('free','premium')),
   store text check (store in ('apple','google','manual')),
   store_ref text,
   status text not null default 'active' check (status in ('active','canceled','expired')),
   started_at timestamptz not null default now(),
   expires_at timestamptz
);
create table public.geofences (          -- "área combinada" (Guia Elo): raio em metros
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   name text not null,
   center_lat double precision not null check (center_lat between -90 and 90),
   center_lng double precision not null check (center_lng between -180 and 180),
   radius_m int not null check (radius_m between 50 and 5000),
   active boolean not null default true,
   authorized_at timestamptz             -- combinada com a pessoa acompanhada
);
create table public.routine_items (      -- lista de rotina (sem alarme automático nesta versão)
   id uuid primary key default gen_random_uuid(),
   elder_id uuid not null references public.elders(id) on delete cascade,
   title text not null, time time not null, done_today boolean not null default false
);
create table public.push_tokens (
   id uuid primary key default gen_random_uuid(),
   user_id uuid not null references public.profiles(id) on delete cascade,
   token text not null unique, platform text not null check (platform in ('android','ios','wear','web')),
   created_at timestamptz not null default now()
);
alter table public.subscriptions enable row level security;
alter table public.geofences      enable row level security;
alter table public.routine_items enable row level security;
alter table public.push_tokens    enable row level security;
create policy "ver assinatura" on public.subscriptions for select using (user_id = auth.uid());
create policy "ver áreas" on public.geofences for select using (is_member(family_of_elder(elder_id)));
create policy "gravar áreas" on public.geofences for all
   using (can_write(family_of_elder(elder_id))) with check (can_write(family_of_elder(elder_id)));
create policy "ver rotina" on public.routine_items for select using (is_member(family_of_elder(elder_id)));
create policy "gravar rotina" on public.routine_items for all
   using (can_write(family_of_elder(elder_id))) with check (can_write(family_of_elder(elder_id)));
create policy "tokens próprios" on public.push_tokens for all
   using (user_id = auth.uid()) with check (user_id = auth.uid());
