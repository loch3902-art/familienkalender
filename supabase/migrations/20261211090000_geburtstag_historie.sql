-- =====================================================================
-- Geburtstage: Versandhistorie bleibt erhalten, wenn ein Geburtstag
-- gelöscht wird.
--
-- Vorher: birthday_notifications.birthday_id -> birthdays ON DELETE CASCADE
--         (Löschen eines Geburtstags löscht seine Historie mit)
-- Nachher: ON DELETE SET NULL, der Name steht in person_name.
--
-- Unverändert: alle anderen Tabellen, Policies, Rechte, Cron-Jobs.
-- Bestehende Zeilen werden nur um den Namen ergänzt (person_name).
-- swift-handler braucht keine Änderung: Einträge ohne birthday_id gelten
-- als "nicht mehr berechtigt" und werden nicht gesendet.
--
-- Rückfall: supabase/rollback/20261211090000_geburtstag_historie.rollback.sql
-- =====================================================================
begin;

alter table public.birthday_notifications
  add column person_name text,
  add constraint birthday_notifications_person_name_check
    check (person_name is null or length(person_name) <= 170);

-- vorhandene Einträge mit Namen ergänzen
update public.birthday_notifications n
   set person_name = concat_ws(' ', b.first_name, b.last_name)
  from public.birthdays b
 where b.id = n.birthday_id and n.person_name is null;

alter table public.birthday_notifications
  alter column birthday_id drop not null,
  drop constraint birthday_notifications_birthday_id_fkey,
  add constraint birthday_notifications_birthday_id_fkey
    foreign key (birthday_id) references public.birthdays (id) on delete set null;

-- Einreihen schreibt jetzt den Namen mit (gleiche Signatur, gleiche Rechte)
create or replace function public.queue_birthday_notifications(p_date date, p_scheduled_for timestamptz)
 returns integer
 language sql
 volatile security definer
 set search_path to ''
as $function$
  with ins as (
    insert into public.birthday_notifications
      (birthday_id, family_id, user_id, endpoint, occurrence_date, scheduled_for, person_name)
    select r.birthday_id, r.family_id, r.user_id, r.endpoint, p_date, p_scheduled_for,
           concat_ws(' ', r.first_name, r.last_name)
    from public.birthday_push_recipients(p_date) r
    on conflict (birthday_id, occurrence_date, endpoint) do nothing
    returning 1
  )
  select count(*)::integer from ins;
$function$;

commit;
