-- Vor UND nach jeder Migration ausführen und Ergebnisse vergleichen.
-- Liest nur Strukturen und Zeilenanzahlen, keine Inhalte.
select 'rows' as art, 'families' as objekt, count(*)::text as wert from public.families
union all select 'rows','family_members',        count(*)::text from public.family_members
union all select 'rows','calendar_events',       count(*)::text from public.calendar_events
union all select 'rows','family_invites',        count(*)::text from public.family_invites
union all select 'rows','push_subscriptions',    count(*)::text from public.push_subscriptions
union all select 'rows','push_notification_log', count(*)::text from public.push_notification_log
union all select 'log_status', status, count(*)::text from public.push_notification_log group by status
union all select 'policy', tablename||'.'||policyname, cmd from pg_policies where schemaname='public'
union all select 'index', tablename||'.'||indexname, '' from pg_indexes where schemaname='public'
union all select 'fn_exec', p.proname,
       'anon='||has_function_privilege('anon', p.oid, 'execute')||
       ' auth='||has_function_privilege('authenticated', p.oid, 'execute')
  from pg_proc p where p.pronamespace = 'public'::regnamespace
union all select 'constraint', conname, pg_get_constraintdef(oid)
  from pg_constraint where conrelid = 'public.push_notification_log'::regclass and contype = 'c'
order by 1, 2;
