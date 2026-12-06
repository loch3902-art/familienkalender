-- Zeilenzahlen in Produktion (nur Zählung, keine Inhalte) – direkt nach dem Backup ausführen
select 'public.families' t, count(*) from public.families
union all select 'public.family_members', count(*) from public.family_members
union all select 'public.calendar_events', count(*) from public.calendar_events
union all select 'public.family_invites', count(*) from public.family_invites
union all select 'public.push_subscriptions', count(*) from public.push_subscriptions
union all select 'public.push_notification_log', count(*) from public.push_notification_log
union all select 'auth.users', count(*) from auth.users
union all select 'auth.identities', count(*) from auth.identities
union all select 'cron.job', count(*) from cron.job
order by 1;
