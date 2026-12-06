-- PROBELAUF für 20261206170400_rls_optimierung
-- Führt die Migration in einer Transaktion aus, prüft das Ergebnis und macht
-- am Ende ALLES rückgängig (ROLLBACK). In Produktion bleibt nichts zurück.
-- Hinweis: Während des Probelaufs (wenige Millisekunden) sind die betroffenen
-- Tabellen kurz gesperrt.
begin;
-- Punkt 7: RLS-Richtlinien beschleunigen – gleiche Regeln, gleiche Namen
-- Idee: Die Familien des angemeldeten Nutzers werden pro Abfrage EINMAL
-- ermittelt (my_family_ids) statt für jede Zeile erneut (is_family_member).
-- auth.uid() wird als (select auth.uid()) einmal pro Abfrage ausgewertet.
-- is_family_member() bleibt bestehen (wird von create_family_invite und evtl.
-- von der App genutzt).

-- Hilfsfunktion: alle Familien des angemeldeten Nutzers
create or replace function public.my_family_ids()
 returns setof uuid
 language sql
 stable security definer
 set search_path to ''
as $function$
  select fm.family_id
  from public.family_members fm
  where fm.user_id = (select auth.uid());
$function$;

revoke execute on function public.my_family_ids() from public, anon;
grant  execute on function public.my_family_ids() to authenticated;

-- calendar_events -------------------------------------------------------
drop policy "Family members can view events"   on public.calendar_events;
drop policy "Family members can add events"    on public.calendar_events;
drop policy "Family members can update events" on public.calendar_events;
drop policy "Family members can delete events" on public.calendar_events;

create policy "Family members can view events" on public.calendar_events
  for select to authenticated
  using (family_id in (select public.my_family_ids()));
create policy "Family members can add events" on public.calendar_events
  for insert to authenticated
  with check (family_id in (select public.my_family_ids())
              and created_by = (select auth.uid()));
create policy "Family members can update events" on public.calendar_events
  for update to authenticated
  using      (family_id in (select public.my_family_ids()))
  with check (family_id in (select public.my_family_ids()));
create policy "Family members can delete events" on public.calendar_events
  for delete to authenticated
  using (family_id in (select public.my_family_ids()));

-- families --------------------------------------------------------------
drop policy "Family members can view families"   on public.families;
drop policy "Family members can update families" on public.families;
drop policy "Users can create families"          on public.families;

create policy "Family members can view families" on public.families
  for select to authenticated
  using (id in (select public.my_family_ids()));
create policy "Family members can update families" on public.families
  for update to authenticated
  using      (id in (select public.my_family_ids()))
  with check (id in (select public.my_family_ids()));
create policy "Users can create families" on public.families
  for insert to authenticated
  with check (created_by = (select auth.uid()));

-- family_members --------------------------------------------------------
drop policy "Family members can view members"        on public.family_members;
drop policy "Users can add themselves to own family" on public.family_members;

create policy "Family members can view members" on public.family_members
  for select to authenticated
  using (family_id in (select public.my_family_ids()));
create policy "Users can add themselves to own family" on public.family_members
  for insert to authenticated
  with check (user_id = (select auth.uid())
              and public.can_add_self_to_family(family_id));

-- push_subscriptions ----------------------------------------------------
drop policy "Users can view own push subscriptions"     on public.push_subscriptions;
drop policy "Users can register own push subscriptions" on public.push_subscriptions;
drop policy "Users can update own push subscriptions"   on public.push_subscriptions;
drop policy "Users can delete own push subscriptions"   on public.push_subscriptions;

create policy "Users can view own push subscriptions" on public.push_subscriptions
  for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can register own push subscriptions" on public.push_subscriptions
  for insert to authenticated
  with check (user_id = (select auth.uid())
              and family_id in (select public.my_family_ids()));
create policy "Users can update own push subscriptions" on public.push_subscriptions
  for update to authenticated
  using      (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
              and family_id in (select public.my_family_ids()));
create policy "Users can delete own push subscriptions" on public.push_subscriptions
  for delete to authenticated
  using (user_id = (select auth.uid()));


-- ===== Prüfungen =====
-- Sichtbarkeit je Benutzer: Zahlen müssen den Werten VOR der Migration entsprechen.
-- <USER_UUID> durch die ID eines echten Kontos ersetzen (nur Zählung, keine Inhalte).
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub','<USER_UUID>','role','authenticated')::text, true);
select (select count(*) from public.families) fam, (select count(*) from public.family_members) mem,
       (select count(*) from public.calendar_events) ev, (select count(*) from public.push_subscriptions) subs;
reset role;

rollback;  -- NICHT durch commit ersetzen
