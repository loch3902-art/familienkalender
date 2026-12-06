-- =====================================================================
-- Familienkalender – Baseline-Migration (Ausgangsbasis)
-- Projekt: jdqbbyzrlxwfbncckqup ("Famielienkalender")
-- Stand:   2026-12-06, rekonstruiert aus dem Systemkatalog (nur lesend)
--
-- ZWECK
--   Beschreibt die komplette eigene Datenbankstruktur (Schema public,
--   Cron-Job, Realtime) so, wie sie heute in Produktion existiert.
--   Enthält KEINE Daten und KEINE Geheimnisse.
--
-- WICHTIG
--   * In PRODUKTION NICHT AUSFÜHREN. Dort existiert alles bereits.
--     In Produktion wird diese Migration nur als "bereits angewendet"
--     markiert (supabase migration repair ... --status applied).
--   * Ausführen nur in einer LEEREN Datenbank (Testprojekt, lokale
--     Entwicklung oder Wiederherstellung nach einem Totalverlust).
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Erweiterungen (Lage wie in Produktion)
-- ---------------------------------------------------------------------
create extension if not exists pgcrypto      with schema extensions;
create extension if not exists "uuid-ossp"   with schema extensions;
create extension if not exists pg_net        with schema public;   -- Hinweis: Advisor empfiehlt eigenes Schema
create extension if not exists pg_cron;                              -- liegt in pg_catalog
-- supabase_vault (Schema vault) und pg_stat_statements sind auf Supabase vorinstalliert.

-- ---------------------------------------------------------------------
-- 2. Tabellen
-- ---------------------------------------------------------------------
create table public.families (
  id          uuid        not null default gen_random_uuid(),
  name        text        not null,
  created_by  uuid        not null,
  created_at  timestamptz not null default now(),
  constraint families_pkey primary key (id),
  constraint families_created_by_fkey foreign key (created_by) references auth.users (id)
);

create table public.family_members (
  family_id   uuid        not null,
  user_id     uuid        not null,
  role        text        not null default 'member'::text,
  created_at  timestamptz not null default now(),
  constraint family_members_pkey primary key (family_id, user_id),
  constraint family_members_family_id_fkey foreign key (family_id) references public.families (id) on delete cascade,
  constraint family_members_user_id_fkey   foreign key (user_id)   references auth.users (id)      on delete cascade
);

create table public.calendar_events (
  id                uuid        not null default gen_random_uuid(),
  family_id         uuid        not null,
  title             text        not null,
  description       text,
  starts_at         timestamptz not null,
  ends_at           timestamptz,
  category          text                 default 'Familie'::text,
  reminder_minutes  integer,
  created_by        uuid        not null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint calendar_events_pkey primary key (id),
  constraint calendar_events_family_id_fkey  foreign key (family_id)  references public.families (id) on delete cascade,
  constraint calendar_events_created_by_fkey foreign key (created_by) references auth.users (id)
);

create table public.family_invites (
  id          uuid        not null default gen_random_uuid(),
  family_id   uuid        not null,
  code        text        not null,
  created_by  uuid        not null,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default (now() + '7 days'::interval),
  used_at     timestamptz,
  used_by     uuid,
  constraint family_invites_pkey primary key (id),
  constraint family_invites_code_key unique (code),
  constraint family_invites_family_id_fkey  foreign key (family_id)  references public.families (id) on delete cascade,
  constraint family_invites_created_by_fkey foreign key (created_by) references auth.users (id),
  constraint family_invites_used_by_fkey    foreign key (used_by)    references auth.users (id)
);

create table public.push_subscriptions (
  endpoint      text        not null,
  user_id       uuid        not null,
  family_id     uuid        not null,
  subscription  jsonb       not null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint push_subscriptions_pkey primary key (endpoint),
  constraint push_subscriptions_family_id_fkey foreign key (family_id) references public.families (id) on delete cascade,
  constraint push_subscriptions_user_id_fkey   foreign key (user_id)   references auth.users (id)      on delete cascade
);

create table public.push_notification_log (
  id             bigint      generated always as identity,
  event_id       uuid        not null,
  user_id        uuid        not null,
  scheduled_for  timestamptz not null,
  sent_at        timestamptz,
  endpoint       text,
  status         text        not null default 'pending'::text,
  attempts       integer     not null default 0,
  last_error     text,
  locked_until   timestamptz,
  constraint push_notification_log_pkey primary key (id),
  constraint push_notification_log_status_check
    check (status = any (array['pending'::text, 'processing'::text, 'sent'::text, 'failed'::text])),
  constraint push_notification_log_event_id_fkey foreign key (event_id) references public.calendar_events (id) on delete cascade,
  constraint push_notification_log_user_id_fkey  foreign key (user_id)  references auth.users (id)             on delete cascade
);

create unique index push_notification_log_device_unique
  on public.push_notification_log using btree (event_id, user_id, scheduled_for, endpoint);
create index push_notification_log_queue_idx
  on public.push_notification_log using btree (status, locked_until);

-- ---------------------------------------------------------------------
-- 3. Funktionen
-- ---------------------------------------------------------------------
create or replace function public.is_family_member(_family_id uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (
    select 1
    from public.family_members
    where family_id = _family_id
      and user_id = auth.uid()
  );
$function$;

create or replace function public.can_add_self_to_family(p_family_id uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.families
    WHERE id = p_family_id
      AND created_by = auth.uid()
  );
$function$;

create or replace function public.create_family(p_name text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  new_family_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Anmeldung erforderlich';
  end if;

  if trim(p_name) = '' then
    raise exception 'Familienname fehlt';
  end if;

  insert into public.families (name, created_by)
  values (trim(p_name), auth.uid())
  returning id into new_family_id;

  insert into public.family_members (family_id, user_id, role)
  values (new_family_id, auth.uid(), 'admin');

  return new_family_id;
end;
$function$;

create or replace function public.create_family_invite(p_family_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_code text;
begin
  if auth.uid() is null then raise exception 'Anmeldung erforderlich'; end if;
  if not public.is_family_member(p_family_id) then raise exception 'Kein Familienzugriff'; end if;

  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  insert into public.family_invites(family_id, code, created_by)
  values (p_family_id, v_code, auth.uid());

  return v_code;
end;
$function$;

create or replace function public.join_family(p_code text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_invite public.family_invites%rowtype;
begin
  if auth.uid() is null then raise exception 'Anmeldung erforderlich'; end if;

  select * into v_invite
  from public.family_invites
  where code = upper(trim(p_code))
    and used_at is null
    and expires_at > now()
  for update;

  if not found then raise exception 'Einladung ungültig oder abgelaufen'; end if;

  insert into public.family_members(family_id, user_id, role)
  values (v_invite.family_id, auth.uid(), 'member')
  on conflict (family_id, user_id) do nothing;

  update public.family_invites
  set used_at = now(), used_by = auth.uid()
  where id = v_invite.id;

  return v_invite.family_id;
end;
$function$;

-- ---------------------------------------------------------------------
-- 4. Row Level Security
-- ---------------------------------------------------------------------
alter table public.families              enable row level security;
alter table public.family_members        enable row level security;
alter table public.calendar_events       enable row level security;
alter table public.family_invites        enable row level security;  -- bewusst ohne Policies (nur über Funktionen)
alter table public.push_subscriptions    enable row level security;
alter table public.push_notification_log enable row level security;  -- bewusst ohne Policies (nur Edge Function)

-- calendar_events
create policy "Family members can view events" on public.calendar_events
  as permissive for select to authenticated
  using (is_family_member(family_id));
create policy "Family members can add events" on public.calendar_events
  as permissive for insert to authenticated
  with check (is_family_member(family_id) and (created_by = auth.uid()));
create policy "Family members can update events" on public.calendar_events
  as permissive for update to authenticated
  using (is_family_member(family_id))
  with check (is_family_member(family_id));
create policy "Family members can delete events" on public.calendar_events
  as permissive for delete to authenticated
  using (is_family_member(family_id));

-- families
create policy "Family members can view families" on public.families
  as permissive for select to authenticated
  using (is_family_member(id));
create policy "Family members can update families" on public.families
  as permissive for update to authenticated
  using (is_family_member(id))
  with check (is_family_member(id));
create policy "Users can create families" on public.families
  as permissive for insert to authenticated
  with check (created_by = auth.uid());

-- family_members
create policy "Family members can view members" on public.family_members
  as permissive for select to authenticated
  using (is_family_member(family_id));
create policy "Users can add themselves to own family" on public.family_members
  as permissive for insert to authenticated
  with check ((user_id = auth.uid()) and can_add_self_to_family(family_id));

-- push_subscriptions
create policy "Users can view own push subscriptions" on public.push_subscriptions
  as permissive for select to authenticated
  using (user_id = auth.uid());
create policy "Users can register own push subscriptions" on public.push_subscriptions
  as permissive for insert to authenticated
  with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id
      and family_members.user_id = auth.uid())));
create policy "Users can update own push subscriptions" on public.push_subscriptions
  as permissive for update to authenticated
  using (user_id = auth.uid())
  with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id
      and family_members.user_id = auth.uid())));
create policy "Users can delete own push subscriptions" on public.push_subscriptions
  as permissive for delete to authenticated
  using (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- 5. Rechte (exakt wie in Produktion; D=TRUNCATE, x=REFERENCES,
--    t=TRIGGER, m=MAINTAIN werden auf Supabase standardmäßig vergeben)
-- ---------------------------------------------------------------------
revoke all on public.families, public.family_members, public.calendar_events,
              public.family_invites, public.push_subscriptions, public.push_notification_log
  from anon, authenticated, service_role;

grant truncate, references, trigger, maintain on
      public.families, public.family_members, public.calendar_events,
      public.push_subscriptions, public.push_notification_log
  to anon;
grant truncate, references, trigger, maintain on
      public.families, public.family_members, public.calendar_events,
      public.family_invites, public.push_subscriptions, public.push_notification_log
  to service_role;
grant truncate, references, trigger, maintain on
      public.families, public.family_members, public.calendar_events,
      public.push_subscriptions, public.push_notification_log
  to authenticated;

-- authenticated (App)
grant select, insert, update, delete on public.calendar_events    to authenticated;
grant select, insert, update         on public.families           to authenticated;
grant select, insert                 on public.family_members     to authenticated;
grant select, insert, update, delete on public.push_subscriptions to authenticated;
-- family_invites, push_notification_log: kein Datenzugriff für die App

-- service_role (Edge Function swift-handler)
grant select                 on public.calendar_events       to service_role;
grant select, delete         on public.push_subscriptions    to service_role;
grant select, insert, update on public.push_notification_log to service_role;

-- Funktionen: heute PUBLIC + authenticated (=> auch anon). Siehe Migration 0002.
grant execute on function public.create_family(text)            to public, authenticated;
grant execute on function public.create_family_invite(uuid)     to public, authenticated;
grant execute on function public.join_family(text)              to public, authenticated;
grant execute on function public.is_family_member(uuid)         to public, authenticated;
revoke execute on function public.can_add_self_to_family(uuid)  from public;
grant execute on function public.can_add_self_to_family(uuid)   to authenticated;

-- ---------------------------------------------------------------------
-- 6. Realtime: Termine werden live an die App übertragen
-- ---------------------------------------------------------------------
alter publication supabase_realtime add table public.calendar_events;

commit;

-- ---------------------------------------------------------------------
-- 7. Cron-Job und Vault (NICHT automatisch ausführen – Werte manuell!)
-- ---------------------------------------------------------------------
-- Die Vault-Geheimnisse müssen mit den echten Werten angelegt werden:
--   select vault.create_secret('<https://PROJEKT-REF.supabase.co>', 'project_url');
--   select vault.create_secret('<SECRET/SERVICE KEY>',             'secret_key');
--   select vault.create_secret('<CRON_SECRET wie in Edge Function>', 'cron_secret');
--
-- select cron.schedule('swift-handler-every-minute', '* * * * *', $cron$
--   SELECT net.http_post(
--     url := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'project_url') || '/functions/v1/swift-handler',
--     headers := jsonb_build_object(
--       'Content-Type', 'application/json',
--       'apikey',        (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'secret_key'),
--       'x-cron-secret', (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'cron_secret')
--     ),
--     body := '{}'::jsonb
--   );
-- $cron$);
