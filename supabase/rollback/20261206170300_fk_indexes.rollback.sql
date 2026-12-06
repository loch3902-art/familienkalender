-- Rückfall zu Punkt 6: nur die neu angelegten Indizes entfernen (keine Daten betroffen)
begin;
drop index if exists public.calendar_events_family_id_starts_at_idx;
drop index if exists public.calendar_events_created_by_idx;
drop index if exists public.calendar_events_reminder_starts_at_idx;
drop index if exists public.families_created_by_idx;
drop index if exists public.family_members_user_id_idx;
drop index if exists public.family_invites_family_id_idx;
drop index if exists public.family_invites_created_by_idx;
drop index if exists public.family_invites_used_by_idx;
drop index if exists public.push_subscriptions_family_id_idx;
drop index if exists public.push_subscriptions_user_id_idx;
drop index if exists public.push_notification_log_user_id_idx;
drop index if exists public.push_notification_log_pending_due_idx;
commit;
