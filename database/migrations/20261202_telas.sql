-- =====================================================================
-- CuidaTech · Telas de saúde, remédios, perfil e modo idoso (RF11–RF16, RF19–RF23, RF30–RF33)
-- Endurece duas políticas do Anexo B que eram frouxas demais para o uso real.
-- =====================================================================

-- 1) Registro de remédio: antes qualquer membro (inclusive "só visualiza") podia gravar.
--    Agora ler = membro; gravar = responsável ou cuidador.
drop policy if exists "logs remédios" on public.medication_logs;
create policy "ver registros de remédio" on public.medication_logs for select
  using (is_member(family_of_elder((select m.elder_id from medications m where m.id = medication_id))));
create policy "gravar registros de remédio" on public.medication_logs for insert
  with check (can_write(family_of_elder((select m.elder_id from medications m where m.id = medication_id))));
create index if not exists medication_logs_med_idx on public.medication_logs (medication_id, logged_at desc);

-- 2) Eventos criados pelo celular (modo idoso / família): só SOS, perdido, estou bem e teste.
--    "quedaPossivel" e "foraArea" só podem vir do relógio/servidor (accept_watch_event, service_role).
--    Sem isso, qualquer membro poderia forjar uma queda.
drop policy if exists "criar eventos" on public.care_events;
create policy "criar eventos" on public.care_events for insert
  with check (
    is_member(family_of_elder(elder_id))
    and type in ('sos', 'perdido', 'estouBem', 'teste')
    and status = 'recebido'
    and occurred_at <= now() + interval '5 minutes'
  );

-- 3) Contatos de emergência: no máximo 10 por pessoa (evita lista infinita no modo idoso).
create or replace function public.contacts_limit() returns trigger
language plpgsql as $$
begin
  if (select count(*) from contacts where elder_id = new.elder_id) >= 10 then
    raise exception 'limite de 10 contatos' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists contacts_limit_trg on public.contacts;
create trigger contacts_limit_trg before insert on public.contacts
  for each row execute function public.contacts_limit();

-- 4) Sinais vitais: o responsável/cuidador também pode corrigir ou apagar um registro errado.
create policy "apagar sinais" on public.vitals for delete
  using (can_write(family_of_elder(elder_id)));
