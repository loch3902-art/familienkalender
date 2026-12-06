-- Rückfall zu Punkt 7: exakt die bisherigen Richtlinien wiederherstellen
begin;

alter policy "Family members can view events" on public.calendar_events
  to authenticated using (is_family_member(family_id));
alter policy "Family members can add events" on public.calendar_events
  to authenticated with check (is_family_member(family_id) and (created_by = auth.uid()));
alter policy "Family members can update events" on public.calendar_events
  to authenticated using (is_family_member(family_id)) with check (is_family_member(family_id));
alter policy "Family members can delete events" on public.calendar_events
  to authenticated using (is_family_member(family_id));

alter policy "Family members can view families" on public.families
  to authenticated using (is_family_member(id));
alter policy "Family members can update families" on public.families
  to authenticated using (is_family_member(id)) with check (is_family_member(id));
alter policy "Users can create families" on public.families
  to authenticated with check (created_by = auth.uid());

alter policy "Family members can view members" on public.family_members
  to authenticated using (is_family_member(family_id));
alter policy "Users can add themselves to own family" on public.family_members
  to authenticated with check ((user_id = auth.uid()) and can_add_self_to_family(family_id));

alter policy "Users can view own push subscriptions" on public.push_subscriptions
  to authenticated using (user_id = auth.uid());
alter policy "Users can register own push subscriptions" on public.push_subscriptions
  to authenticated with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id and family_members.user_id = auth.uid())));
alter policy "Users can update own push subscriptions" on public.push_subscriptions
  to authenticated using (user_id = auth.uid()) with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id and family_members.user_id = auth.uid())));
alter policy "Users can delete own push subscriptions" on public.push_subscriptions
  to authenticated using (user_id = auth.uid());

-- my_family_ids() bleibt bestehen (unbenutzt, harmlos). Optional danach:
-- drop function if exists public.my_family_ids();

commit;
