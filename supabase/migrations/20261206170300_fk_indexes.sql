-- Punkt 6: fehlende Indizes ergänzen
-- Die Tabellen sind sehr klein (je <= 2 Zeilen); CREATE INDEX sperrt nur
-- Millisekunden. Bei großen Tabellen wäre CREATE INDEX CONCURRENTLY
-- (außerhalb einer Transaktion) zu verwenden.
begin;

-- calendar_events: Kalenderansicht "Termine meiner Familie im Zeitraum"
create index if not exists calendar_events_family_id_starts_at_idx
  on public.calendar_events (family_id, starts_at);
create index if not exists calendar_events_created_by_idx
  on public.calendar_events (created_by);
-- Edge Function: nur Termine mit Erinnerung im Zeitfenster
create index if not exists calendar_events_reminder_starts_at_idx
  on public.calendar_events (starts_at) where reminder_minutes is not null;

-- families
create index if not exists families_created_by_idx
  on public.families (created_by);

-- family_members: "In welchen Familien bin ich?" (RLS, Punkt 7)
create index if not exists family_members_user_id_idx
  on public.family_members (user_id);

-- family_invites
create index if not exists family_invites_family_id_idx
  on public.family_invites (family_id);
create index if not exists family_invites_created_by_idx
  on public.family_invites (created_by);
create index if not exists family_invites_used_by_idx
  on public.family_invites (used_by);

-- push_subscriptions
create index if not exists push_subscriptions_family_id_idx
  on public.push_subscriptions (family_id);
create index if not exists push_subscriptions_user_id_idx
  on public.push_subscriptions (user_id);

-- push_notification_log
create index if not exists push_notification_log_user_id_idx
  on public.push_notification_log (user_id);
-- Warteschlange: fällige offene Jobs
create index if not exists push_notification_log_pending_due_idx
  on public.push_notification_log (scheduled_for) where status = 'pending';

commit;
