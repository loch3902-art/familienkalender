-- PROBELAUF für 20261206170200_function_privileges
-- Führt die Migration in einer Transaktion aus, prüft das Ergebnis und macht
-- am Ende ALLES rückgängig (ROLLBACK). In Produktion bleibt nichts zurück.
-- Hinweis: Während des Probelaufs (wenige Millisekunden) sind die betroffenen
-- Tabellen kurz gesperrt.
begin;
-- Punkt 4: SECURITY-DEFINER-Funktionen nur für angemeldete Nutzer
-- Heute kann jeder (Rolle PUBLIC und damit anon) diese Funktionen über
-- /rest/v1/rpc/... aufrufen. Die Funktionen prüfen intern auth.uid(),
-- ein Datenleck besteht nicht – trotzdem sollen sie nicht öffentlich sein.

revoke execute on function public.create_family(text)           from public, anon;
revoke execute on function public.create_family_invite(uuid)    from public, anon;
revoke execute on function public.join_family(text)             from public, anon;
revoke execute on function public.is_family_member(uuid)        from public, anon;
revoke execute on function public.can_add_self_to_family(uuid)  from public, anon;

-- angemeldete Nutzer behalten den Zugriff (bereits vorhanden, hier explizit)
grant execute on function public.create_family(text)           to authenticated;
grant execute on function public.create_family_invite(uuid)    to authenticated;
grant execute on function public.join_family(text)             to authenticated;
grant execute on function public.is_family_member(uuid)        to authenticated;
grant execute on function public.can_add_self_to_family(uuid)  to authenticated;


-- Optional (Härtung, nicht nötig für die App): TRUNCATE/TRIGGER/REFERENCES/MAINTAIN
-- für anon und authenticated entziehen. Über die REST-API sind diese Rechte
-- nicht nutzbar, sie werden von Supabase standardmäßig vergeben.
-- revoke truncate, references, trigger, maintain on
--   public.families, public.family_members, public.calendar_events,
--   public.push_subscriptions, public.push_notification_log
--   from anon, authenticated;

-- ===== Prüfungen =====
select p.proname, has_function_privilege('anon', p.oid, 'execute') as anon,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated
from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f'
  and p.proname in ('create_family','create_family_invite','join_family','is_family_member','can_add_self_to_family');
-- erwartet: anon=false, authenticated=true

rollback;  -- NICHT durch commit ersetzen
