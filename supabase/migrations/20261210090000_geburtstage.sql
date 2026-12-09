-- =====================================================================
-- Geburtstagsfunktion (Modul "Geburtstage")
--
-- Neu:  birthdays, birthday_notification_settings, birthday_notifications,
--       Funktionen birthday_occurs_on, birthday_push_recipients,
--       queue_birthday_notifications, birthdays_touch_updated_at,
--       RLS-Policies, Rechte, Realtime für birthdays.
-- Unverändert: alle bestehenden Tabellen, Policies, Funktionen, Cron-Jobs.
-- Es werden keine bestehenden Daten verändert.
--
-- Geburtstage werden NICHT jährlich kopiert: eine Zeile mit Monat und Tag,
-- die Anzeige pro Jahr wird berechnet. 29.02. erscheint in Nicht-Schaltjahren
-- am 28.02. (Funktion birthday_occurs_on, im Frontend identisch).
--
-- Rückfall: supabase/rollback/20261210090000_geburtstage.rollback.sql
-- =====================================================================
begin;

-- ---------------------------------------------------------------------
-- 1. Stammdaten
-- ---------------------------------------------------------------------
create table public.birthdays (
  id          uuid        not null default gen_random_uuid(),
  family_id   uuid        not null,
  first_name  text        not null,
  last_name   text,
  birth_month smallint    not null,
  birth_day   smallint    not null,
  birth_year  smallint,
  category    text        not null default 'Familie',
  photo_path  text,
  note        text,
  created_by  uuid        not null default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint birthdays_pkey primary key (id),
  constraint birthdays_family_id_fkey  foreign key (family_id)  references public.families (id) on delete cascade,
  constraint birthdays_created_by_fkey foreign key (created_by) references auth.users (id),
  constraint birthdays_first_name_check check (length(btrim(first_name)) between 1 and 80),
  constraint birthdays_last_name_check  check (last_name is null or length(btrim(last_name)) between 1 and 80),
  constraint birthdays_month_check      check (birth_month between 1 and 12),
  constraint birthdays_day_check        check (birth_day between 1 and 31),
  constraint birthdays_year_check       check (birth_year is null or birth_year between 1900 and 2100),
  constraint birthdays_category_check   check (category in ('Familie', 'Freunde', 'Bekannte')),
  constraint birthdays_note_check       check (note is null or length(note) <= 1000),
  constraint birthdays_photo_path_check check (photo_path is null or length(photo_path) <= 300),
  -- gültiger Kalendertag; 29.02. nur ohne Jahr oder in einem Schaltjahr
  constraint birthdays_valid_day check (
    birth_day <= case when birth_month = 2 then 29
                      when birth_month in (4, 6, 9, 11) then 30
                      else 31 end
    and (birth_year is null or birth_month <> 2 or birth_day <> 29
         or (birth_year % 4 = 0 and (birth_year % 100 <> 0 or birth_year % 400 = 0)))
  )
);

create index birthdays_family_month_day_idx on public.birthdays (family_id, birth_month, birth_day);
create index birthdays_created_by_idx       on public.birthdays (created_by);

-- ---------------------------------------------------------------------
-- 2. Persönliche Einstellung (fehlende Zeile = aktiviert)
-- ---------------------------------------------------------------------
create table public.birthday_notification_settings (
  family_id  uuid        not null,
  user_id    uuid        not null,
  enabled    boolean     not null default true,
  updated_at timestamptz not null default now(),
  constraint birthday_notification_settings_pkey primary key (family_id, user_id),
  constraint birthday_notification_settings_member_fkey
    foreign key (family_id, user_id) references public.family_members (family_id, user_id) on delete cascade
);

create index birthday_notification_settings_user_id_idx on public.birthday_notification_settings (user_id);

-- ---------------------------------------------------------------------
-- 3. Versandprotokoll: höchstens eine Nachricht je Geburtstag, Tag und Gerät
-- ---------------------------------------------------------------------
create table public.birthday_notifications (
  id              bigint      generated always as identity,
  birthday_id     uuid        not null,
  family_id       uuid        not null,
  user_id         uuid        not null,
  endpoint        text        not null,
  occurrence_date date        not null,   -- Gratulationstag (Europe/Berlin)
  scheduled_for   timestamptz not null,   -- 08:00 Europe/Berlin
  status          text        not null default 'pending',
  attempts        integer     not null default 0,
  last_error      text,
  locked_until    timestamptz,
  created_at      timestamptz not null default now(),
  sent_at         timestamptz,
  constraint birthday_notifications_pkey primary key (id),
  constraint birthday_notifications_birthday_id_fkey foreign key (birthday_id) references public.birthdays (id) on delete cascade,
  constraint birthday_notifications_family_id_fkey   foreign key (family_id)   references public.families (id)  on delete cascade,
  constraint birthday_notifications_user_id_fkey     foreign key (user_id)     references auth.users (id)       on delete cascade,
  constraint birthday_notifications_status_check
    check (status in ('pending', 'processing', 'sent', 'failed', 'cancelled')),
  constraint birthday_notifications_once_per_device unique (birthday_id, occurrence_date, endpoint)
);

create index birthday_notifications_queue_idx
  on public.birthday_notifications (occurrence_date, status)
  where status in ('pending', 'processing', 'failed');
create index birthday_notifications_user_id_idx   on public.birthday_notifications (user_id);
create index birthday_notifications_family_id_idx on public.birthday_notifications (family_id);

-- ---------------------------------------------------------------------
-- 4. Funktionen
-- ---------------------------------------------------------------------

-- Schaltjahrregel an einer Stelle
create or replace function public.birthday_occurs_on(p_month integer, p_day integer, p_date date)
 returns boolean
 language sql
 immutable
 set search_path to ''
as $function$
  select (p_month = extract(month from p_date)::int and p_day = extract(day from p_date)::int)
      or (p_month = 2 and p_day = 29
          and extract(month from p_date)::int = 2 and extract(day from p_date)::int = 28
          and extract(day from (date_trunc('month', p_date) + interval '1 month - 1 day'))::int = 28);
$function$;

-- Empfänger eines Tages: Geburtstag + Mitglied + registriertes Gerät + Einstellung an
create or replace function public.birthday_push_recipients(p_date date)
 returns table (birthday_id uuid, family_id uuid, user_id uuid, endpoint text,
                first_name text, last_name text)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select b.id, b.family_id, s.user_id, s.endpoint, b.first_name, b.last_name
  from public.birthdays b
  join public.family_members fm
    on fm.family_id = b.family_id
  join public.push_subscriptions s
    on s.user_id = fm.user_id and s.family_id = b.family_id
  left join public.birthday_notification_settings st
    on st.family_id = b.family_id and st.user_id = fm.user_id
  where public.birthday_occurs_on(b.birth_month, b.birth_day, p_date)
    and coalesce(st.enabled, true);
$function$;

-- Einreihen, idempotent: weitere Aufrufe am selben Tag fügen nichts hinzu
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

-- updated_at automatisch setzen (nur neue Tabellen)
create or replace function public.birthdays_touch_updated_at()
 returns trigger
 language plpgsql
 set search_path to ''
as $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;

create trigger birthdays_touch_updated_at
  before update on public.birthdays
  for each row execute function public.birthdays_touch_updated_at();
create trigger birthday_notification_settings_touch_updated_at
  before update on public.birthday_notification_settings
  for each row execute function public.birthdays_touch_updated_at();

-- ---------------------------------------------------------------------
-- 5. Row Level Security
-- ---------------------------------------------------------------------
alter table public.birthdays                      enable row level security;
alter table public.birthday_notification_settings enable row level security;
alter table public.birthday_notifications         enable row level security;  -- bewusst ohne Policies (nur swift-handler)

create policy "Family members can view birthdays" on public.birthdays
  as permissive for select to authenticated
  using (family_id in (select public.my_family_ids()));
create policy "Family members can add birthdays" on public.birthdays
  as permissive for insert to authenticated
  with check (family_id in (select public.my_family_ids())
              and created_by = (select auth.uid()));
create policy "Family members can update birthdays" on public.birthdays
  as permissive for update to authenticated
  using      (family_id in (select public.my_family_ids()))
  with check (family_id in (select public.my_family_ids()));
create policy "Family members can delete birthdays" on public.birthdays
  as permissive for delete to authenticated
  using (family_id in (select public.my_family_ids()));

create policy "Users manage own birthday settings" on public.birthday_notification_settings
  as permissive for all to authenticated
  using      (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
              and family_id in (select public.my_family_ids()));

-- ---------------------------------------------------------------------
-- 6. Rechte (Supabase vergibt in public standardmäßig alles -> erst entziehen)
-- ---------------------------------------------------------------------
revoke all on public.birthdays, public.birthday_notification_settings, public.birthday_notifications
  from anon, authenticated, service_role;

-- App: family_id und created_by sind nach dem Anlegen nicht änderbar
grant select, delete on public.birthdays to authenticated;
grant insert (family_id, first_name, last_name, birth_month, birth_day, birth_year,
              category, photo_path, note, created_by)
  on public.birthdays to authenticated;
grant update (first_name, last_name, birth_month, birth_day, birth_year,
              category, photo_path, note)
  on public.birthdays to authenticated;
grant select, insert, update on public.birthday_notification_settings to authenticated;

-- swift-handler
grant select         on public.birthdays              to service_role;
grant select, update on public.birthday_notifications to service_role;

revoke execute on function public.birthday_push_recipients(date)                  from public, anon, authenticated;
revoke execute on function public.queue_birthday_notifications(date, timestamptz) from public, anon, authenticated;
grant  execute on function public.birthday_push_recipients(date)                  to service_role;
grant  execute on function public.queue_birthday_notifications(date, timestamptz) to service_role;
revoke execute on function public.birthdays_touch_updated_at()                    from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 7. Live-Synchronisierung
-- ---------------------------------------------------------------------
alter publication supabase_realtime add table public.birthdays;

commit;
