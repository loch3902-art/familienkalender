-- Punkt 7: RLS-Richtlinien beschleunigen – gleiche Regeln, gleiche Namen
-- Idee: Die Familien des angemeldeten Nutzers werden pro Abfrage EINMAL
-- ermittelt (my_family_ids) statt für jede Zeile erneut (is_family_member).
-- auth.uid() wird als (select auth.uid()) einmal pro Abfrage ausgewertet.
-- is_family_member() bleibt bestehen (wird von create_family_invite und evtl.
-- von der App genutzt).
-- Umsetzung per ALTER POLICY: die Regeln werden in einem Schritt angepasst,
-- es gibt keinen Moment ohne Regel, und nichts wird gelöscht.
begin;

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

alter policy "Family members can view events" on public.calendar_events
  to authenticated
  using (family_id in (select public.my_family_ids()));
alter policy "Family members can add events" on public.calendar_events
  to authenticated
  with check (family_id in (select public.my_family_ids())
              and created_by = (select auth.uid()));
alter policy "Family members can update events" on public.calendar_events
  to authenticated
  using      (family_id in (select public.my_family_ids()))
  with check (family_id in (select public.my_family_ids()));
alter policy "Family members can delete events" on public.calendar_events
  to authenticated
  using (family_id in (select public.my_family_ids()));

-- families --------------------------------------------------------------

alter policy "Family members can view families" on public.families
  to authenticated
  using (id in (select public.my_family_ids()));
alter policy "Family members can update families" on public.families
  to authenticated
  using      (id in (select public.my_family_ids()))
  with check (id in (select public.my_family_ids()));
alter policy "Users can create families" on public.families
  to authenticated
  with check (created_by = (select auth.uid()));

-- family_members --------------------------------------------------------

alter policy "Family members can view members" on public.family_members
  to authenticated
  using (family_id in (select public.my_family_ids()));
alter policy "Users can add themselves to own family" on public.family_members
  to authenticated
  with check (user_id = (select auth.uid())
              and public.can_add_self_to_family(family_id));

-- push_subscriptions ----------------------------------------------------

alter policy "Users can view own push subscriptions" on public.push_subscriptions
  to authenticated
  using (user_id = (select auth.uid()));
alter policy "Users can register own push subscriptions" on public.push_subscriptions
  to authenticated
  with check (user_id = (select auth.uid())
              and family_id in (select public.my_family_ids()));
alter policy "Users can update own push subscriptions" on public.push_subscriptions
  to authenticated
  using      (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
              and family_id in (select public.my_family_ids()));
alter policy "Users can delete own push subscriptions" on public.push_subscriptions
  to authenticated
  using (user_id = (select auth.uid()));

commit;
