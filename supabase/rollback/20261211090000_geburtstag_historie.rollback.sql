-- Rückfall zu 20261211090000_geburtstag_historie.sql
-- ACHTUNG: Historie-Einträge gelöschter Geburtstage (birthday_id ist leer)
-- müssen dafür gelöscht werden, weil birthday_id wieder Pflicht wird.
begin;

create or replace function public.queue_birthday_notifications(p_date date, p_scheduled_for timestamptz)
 returns integer
 language sql
 volatile security definer
 set search_path to ''
as $function$
  with ins as (
    insert into public.birthday_notifications
      (birthday_id, family_id, user_id, endpoint, occurrence_date, scheduled_for)
    select r.birthday_id, r.family_id, r.user_id, r.endpoint, p_date, p_scheduled_for
    from public.birthday_push_recipients(p_date) r
    on conflict (birthday_id, occurrence_date, endpoint) do nothing
    returning 1
  )
  select count(*)::integer from ins;
$function$;

delete from public.birthday_notifications where birthday_id is null;

alter table public.birthday_notifications
  drop constraint birthday_notifications_birthday_id_fkey,
  add constraint birthday_notifications_birthday_id_fkey
    foreign key (birthday_id) references public.birthdays (id) on delete cascade,
  alter column birthday_id set not null,
  drop constraint birthday_notifications_person_name_check,
  drop column person_name;

commit;
