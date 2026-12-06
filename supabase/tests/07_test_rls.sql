-- Test zu Punkt 7 (vor UND nach der Migration ausführen, Zahlen müssen gleich sein).
-- <USER_UUID_A> = ID eines Familienmitglieds (Dashboard > Authentication > Users)
-- Läuft in einer Transaktion, wird zurückgerollt, liest nur Zeilenanzahlen.
begin;
  set local role authenticated;
  select set_config('request.jwt.claims',
         json_build_object('sub', '<USER_UUID_A>', 'role', 'authenticated')::text, true);

  select 'families'          as tabelle, count(*) from public.families
  union all select 'family_members',     count(*) from public.family_members
  union all select 'calendar_events',    count(*) from public.calendar_events
  union all select 'push_subscriptions', count(*) from public.push_subscriptions
  union all select 'family_invites',     count(*) from public.family_invites;   -- erwartet: Fehler 42501 (kein Zugriff) -> dann diese Zeile entfernen

  -- Fremde Familie darf nicht sichtbar sein:
  select count(*) as fremde_termine
  from public.calendar_events
  where family_id not in (select family_id from public.family_members
                          where user_id = '<USER_UUID_A>');                   -- erwartet: 0
rollback;

-- Nicht angemeldet (anon): darf nichts sehen
begin;
  set local role anon;
  select count(*) from public.calendar_events;   -- erwartet: Fehler 42501 (permission denied)
rollback;

-- Performance-Nachweis (nach Migration): Plan zeigt "InitPlan"/"hashed SubPlan"
begin;
  set local role authenticated;
  select set_config('request.jwt.claims',
         json_build_object('sub', '<USER_UUID_A>', 'role', 'authenticated')::text, true);
  explain select * from public.calendar_events
   where starts_at >= now() - interval '1 month' order by starts_at;
rollback;
